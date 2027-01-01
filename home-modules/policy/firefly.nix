{
  config,
  lib,
  pkgs,
  user,
  machine,
  ...
}:
with lib;
let
  inherit (import ./lib.nix { inherit lib user; }) mkWorkScopes;
  settings = config.programs.quartermaster.worklog.settings;
  # Every claude harness serves every claude model; a project's `accounts` picks among them.
  claudeChannels =
    model:
    map
      (harness: {
        inherit harness;
        args = [
          "--model"
          model
        ];
      })
      (
        [ "claude" ]
        ++ map (name: "claude-${name}") (lib.remove "claude" config.programs.quartermaster.claudeAccounts)
      );
  # A project whose sandboxed runs may also go to shirka.
  sharedWithShirka = {
    pool = [
      machine.alias
      "shirka"
    ];
    isolation = [ "playpen" ];
  };
in
{
  config = mkIf machine.features.firefly (mkMerge [
    (mkWorkScopes {
      name = "firefly";
      emailSuffix = "@firefly.engineering";
      githubOrgs = [
        "firefly-engineering"
      ];
    })

    {
      programs.jujutsu.scopes.firefly.settings = {
        remotes.origin.auto-track-bookmarks = "glob:*";
      };

      programs.gcloud = {
        enable = true;
        # need the most recent version of the SDK
        basePackage = pkgs.master.google-cloud-sdk;
        extraComponents =
          components: with components; [
            app-engine-go
            app-engine-python
            app-engine-python-extras
            cloud-run-proxy
            docker-credential-gcr
            gke-gcloud-auth-plugin
            log-streaming
            terraform-tools
          ];
      };

      programs.claude-firefly.enable = true;
      home.packages = with pkgs; [
        terraform
        kubie
      ];
    }

    {
      # A personal routing choice, not quartermaster's default: stated in full so upstream
      # default changes can't move it.
      programs.quartermaster.claudeAccounts = [ "claude" ];
      programs.quartermaster.worklog.settings = {
        # Google AI Pro: agy's default (Gemini) model.
        harness.agy = {
          kind = "antigravity";
          command = "agy";
          # Sandboxed on playpen's session phantom (quartermaster#459). Homebrew's `agy` is a
          # launcher: its real binary lives in the Caskroom, granted read-only.
          sandbox_args = [ "--dangerously-skip-permissions" ];
          sandbox_toolchain = [
            "/opt/homebrew/Caskroom/antigravity-cli"
          ]
          ++ settings.harness.claude.sandbox_toolchain;
          # A fresh dispatch adds its checkout to agy's trustedWorkspaces, so agy doesn't stall on
          # the folder-trust prompt; refresh removes it with the checkout.
          trust_file = "~/.gemini/antigravity-cli/settings.json";
        };
        # agy confined holds only playpen's session phantom (quartermaster#459): this minter reads
        # the host's own `agy login`, outside the boundary. Homebrew's agy by path, for bosun's
        # launchd PATH. The agy harness names no account, so it draws on its kind's: `antigravity`.
        account.antigravity = {
          model_minter = [
            "${pkgs.playpen}/bin/playpen-minter-agy"
            "--agy"
            "/opt/homebrew/bin/agy"
          ];
          github_minter = settings.account.claude.github_minter;
        };
      };
    }

    {
      programs.quartermaster.worklog.settings = {
        profile.personal.projects = [
          "firefly-engineering/*"
          "sigma/*"
        ];
        # This checkout is off the <root>/<owner>/<repo> convention; `to=nix` sends land here.
        # toolbox's own devshell is a devenv shell, which cannot be built without its root directory:
        # a playpen run there takes the canned base shell. Its work needs nix, so it runs in the vm guest.
        projects."firefly-engineering/toolbox" = {
          sandbox_devshell = [ "base" ];
          environment = "guest";
          needs = [ "nix" ];
          # Its own devshell is entered in the guest, which takes an impure evaluation (quartermaster#773).
          devenv = true;
        };
        # turnkey and devbox need nix too. turnkey's shell is a devenv one, as toolbox's.
        projects."firefly-engineering/turnkey" = {
          environment = "guest";
          needs = [ "nix" ];
          devenv = true;
        };
        projects."firefly-engineering/devbox" = {
          environment = "guest";
          needs = [ "nix" ];
        };
        # A reviewer reads each sandboxed run of quartermaster before it is published, against the
        # repo's ADRs as trunk has them (quartermaster ADR 0029). Rework stays off.
        projects."firefly-engineering/quartermaster" = sharedWithShirka // {
          stages.review = { };
        };
        projects."firefly-engineering/nix-cache" = sharedWithShirka;
        projects."sigma/systems" = {
          path = "~/.config/nix";
          workspace = "nix";
        };
        # A Linux guest of Tart's per run, with nix inside (quartermaster ADR 0032), for what playpen
        # cannot contain. Its network is open: a weaker boundary than playpen. The key is made by
        # hand: `ssh-keygen -t ed25519 -N "" -f ~/.ssh/quartermaster-guest`.
        environment.guest = {
          kind = "vm";
          base = "${pkgs.quartermaster-guest}#agent";
          ssh_key = "~/.ssh/quartermaster-guest";
          ssh_user = "devbox";
          memory_gb = 8;
        };
        # The machines runs may go to (quartermaster ADR 0033). A project with no `pool` stays on this
        # mac. A launch on shirka finds playpen, claude and agy by name on the PATH there
        # (quartermaster#815). shirka's side is nixos-modules/policy/firefly.nix.
        machine = lib.optionalAttrs machine.features.mac {
          ${machine.alias} = {
            capabilities = [
              "macos"
              "aarch64"
              "nix"
              "playpen"
              "vm"
              "host"
            ]
            ++ lib.attrNames settings.harness;
            # Every run on this mac, whatever its environment, of which one 8 GB guest
            # (quartermaster#818).
            max = 5;
            max_by.vm = 1;
          };
          shirka = {
            rex = "shirka";
            workspace_root = "/home/yann/.local/share/quartermaster/workspaces";
            capabilities = [
              "linux"
              "x86_64"
              "nix"
              "playpen"
              "host"
              "claude"
              "agy"
            ];
            max = 3;
            # quartermaster starts agy through a `#!/bin/sh` script. On NixOS that is
            # bash-interactive, which playpen's floor does not hold; named here, it is granted with
            # its closure.
            harness.agy.sandbox_toolchain = [ "/bin/sh" ];
          };
        };
        # The devshell a sandboxed run gets when its project has no flake (quartermaster#455): toolbox's
        # canned shells, picked by a marker file at the root of trunk; `base` when none matches.
        # `base` also joins every run, behind the project's own tools: a devshell with no git or jj
        # leaves its worker unable to commit (quartermaster#472).
        sandbox_devshell =
          lib.mapAttrs
            (
              name: markers:
              {
                flake = "github:firefly-engineering/toolbox#${name}";
                inherit markers;
              }
              // lib.optionalAttrs (name == "base") { always = true; }
            )
            {
              go = [ "go.mod" ];
              python = [ "pyproject.toml" ];
              rust = [ "Cargo.toml" ];
              typescript = [ "package.json" ];
              base = [ ];
            };
        # The key lives in this mac's Keychain (service quartermaster-linear-firefly-engineering), read
        # without a prompt so bosun can run unattended.
        linear.firefly-engineering.api_key_command = [
          "security"
          "find-generic-password"
          "-s"
          "quartermaster-linear-firefly-engineering"
          "-w"
        ];
        # tuicr ships in the toolbox's vcs-toolchain bundle; by store path, as agents' PATH may lack it.
        review.command = [ "${pkgs.toolbox.vcs-toolchain}/bin/tuicr" ];
        # [tiers] became models and minimums (quartermaster ADR 0024): the list is weakest first, and a
        # tier runs on its minimum or any model above it, by which quota has headroom.
        model = [
          {
            # The weakest: no tier reaches it unless its minimum names it.
            name = "claude-haiku";
            channels = claudeChannels "claude-haiku-5-5";
          }
          {
            name = "agy-default";
            channels = [
              {
                harness = "agy";
                # The `agy usage --json` group bosun paces.
                pool = "Gemini Models";
              }
            ];
          }
          {
            # agy's other quota: work spills here from Gemini before it reaches the Claude
            # subscription. Tiers whose minimum is claude-default never land on it.
            name = "agy-opus";
            channels = [
              {
                harness = "agy";
                args = [
                  "--model"
                  "claude-opus-5-5-high"
                ];
                pool = "Claude and GPT models";
              }
            ];
          }
          {
            # Above agy's quotas and below Opus: work that spills from agy lands here first, and
            # the design tier (triage) asks for no more.
            name = "claude-sonnet";
            channels = claudeChannels "claude-sonnet-5-6";
          }
          {
            # The model is stated: with none, a sandboxed claude takes Sonnet (its profile has no
            # login, so no plan) while the same binary on the host takes Opus.
            name = "claude-default";
            channels = claudeChannels "claude-opus-5-6";
          }
        ];
        tier_minimum = {
          default = "claude-default";
          design = "claude-sonnet";
          basic-implementation = "agy-default";
          refactoring = "agy-default";
        };
        # Surface a lapsing claude login before dispatch stalls on it (quartermaster docs/rituals.md).
        # jq by store path: bosun's launchd agent has no profile PATH.
        rituals = [
          {
            name = "claude-login";
            scope = "harness:claude";
            check = [
              "sh"
              "-c"
              ''claude auth status --json | ${pkgs.jq}/bin/jq -e '.loggedIn and ((.loginExpiresAt[:19] + "Z" | fromdate) > now + 86400)' >/dev/null || { echo "claude: login expires within a day" >&2; exit 1; }''
            ];
            action = [
              "claude"
              "auth"
              "login"
            ];
          }
        ];
      };
      # Every unarchived firefly-engineering repo (owner wildcard), plus these sigma repos;
      # max is per repo, the [dispatch] max bounds the total.
      programs.quartermaster.bosun.settings.projects =
        lib.genAttrs
          [
            "firefly-engineering/*"
            "sigma/integral"
            "sigma/callctl"
            "sigma/sd-mux"
            "sigma/infra"
            "sigma/okf-tools"
          ]
          # bosun triages the new issues of every firefly-engineering repository (quartermaster#492).
          (
            name:
            {
              dispatch.max = 3;
            }
            // lib.optionalAttrs (name == "firefly-engineering/*") { triage = true; }
          )
        // {
          # One turnkey ticket at a time while it is new to unattended runs. An explicit table wins
          # over the wildcard whole, so it restates triage.
          "firefly-engineering/turnkey" = {
            triage = true;
            dispatch.max = 1;
          };
        };
    }
  ]);
}
