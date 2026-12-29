# programs.quartermaster → the worklog tool, bosun, and ~/.config/quartermaster/worklog.toml.
# Its MCP server is registered in claude-code.nix, its skill in agentSkills.nix.
# Projects are found by convention, not listed here (quartermaster#56).
{
  config,
  lib,
  machine,
  pkgs,
  user,
  ...
}:
let
  # Read-only grants that make Xcode's tools and the macOS SDK usable inside a sandbox (playpen's
  # docs/install.md): the bundle, and the host's record that its license was accepted.
  xcodeGrants = [
    "/Applications/Xcode.app"
    "/Library/Preferences/com.apple.dt.Xcode.plist"
  ];
in
{
  programs.quartermaster = {
    worklog = {
      # The vault lives on the macs.
      enable = machine.features.mac;
      settings.vault.repo = "~/src/github.com/${user.githubHandle}/worklog";
      # A personal routing choice, not quartermaster's default: stated in full so upstream default changes can't move it.
      settings.harness = {
        claude = {
          kind = "claude";
          # Unsandboxed agents (session dispatches, spawned sends) run my usual claude: the wrapper
          # that adds the plugin directories, so they have the worklog tools (quartermaster#532).
          # By its profile path, not its store path: the wrapper holds the worklog MCP server's
          # arguments, which name this very file, so the store path would be a cycle.
          command = "${config.home.profileDirectory}/bin/claude";
          # Sandboxed launches take Homebrew's binary, by path: playpen grants a run its program,
          # not what a wrapper execs.
          sandbox_command = "/opt/homebrew/bin/claude";
          # Every fresh dispatch runs inside playpen (quartermaster ADR 0025). The profile inside has
          # none of my settings, so the permission mode comes from here, for sandboxed launches only.
          sandbox = "playpen";
          # Skipping permissions leaves the dangerous-rm check asking, with no countdown for a
          # background subagent: an unattended run then hangs on a dialog. Deny it instead, so the
          # agent rewrites the command and goes on.
          sandbox_args = [
            "--dangerously-skip-permissions"
            "--settings"
            (builtins.toJSON { permissions.denyInsteadOfPrompting = true; })
          ];
          sandbox_toolchain = xcodeGrants;
        };
        # Google AI Pro: agy's default (Gemini) model.
        agy = {
          kind = "antigravity";
          command = "agy";
          # Sandboxed as claude is, on playpen's session phantom (quartermaster#459). Homebrew's
          # `agy` is a launcher: its real binary lives in the Caskroom, granted read-only.
          sandbox = "playpen";
          sandbox_args = [ "--dangerously-skip-permissions" ];
          sandbox_toolchain = [ "/opt/homebrew/Caskroom/antigravity-cli" ] ++ xcodeGrants;
          # A fresh dispatch adds its checkout to agy's trustedWorkspaces, so agy doesn't stall on the
          # folder-trust prompt; refresh removes it with the checkout.
          trust_file = "~/.gemini/antigravity-cli/settings.json";
        };
      };
      # The sandbox for unattended runs (quartermaster ADR 0025). By store path: bosun's launchd
      # agent has no profile PATH. The minters run outside the boundary on every launch and read
      # this mac's Keychain: the `claude setup-token` grant (playpen-anthropic-setup-token) and a
      # read-only GitHub token (quartermaster-sandbox-github-ro), which never enter a sandbox.
      settings.playpen.command = "${pkgs.playpen}/bin/playpen";
      settings.account.claude = {
        model_minter = [
          "${pkgs.playpen}/bin/playpen-minter-anthropic"
          "setup-token"
        ];
        github_minter = [
          (pkgs.writeShellScript "mint-gh-read-only" ''
            set -euo pipefail
            cat >/dev/null # playpen's request, unused: one token serves every route
            /usr/bin/security find-generic-password -s quartermaster-sandbox-github-ro -w \
              | ${pkgs.jq}/bin/jq -Rc '{token: ., expires_at: (now + 3600 | todate)}'
          '')
        ];
        # The usage endpoint's token (quartermaster#393): the host login's, read-only and never
        # refreshed (a refresh would rotate Claude Code's own login). The minter fails on a lapsed
        # token, so quartermaster falls back to the last kept reading until `claude` runs again.
        token_command = [
          (pkgs.writeShellScript "claude-usage-token" ''
            set -euo pipefail
            printf '%s' '{"version":1,"route":{"host":"api.anthropic.com","path_prefix":"/"},"scope":null}' \
              | ${pkgs.playpen}/bin/playpen-minter-anthropic host-login \
              | ${pkgs.jq}/bin/jq -er .token
          '')
        ];
      };
      # This checkout is off the <root>/<owner>/<repo> convention; `to=nix` sends land here.
      # toolbox's own devshell is a devenv shell, which cannot be built without its root directory:
      # a playpen run there takes the canned base shell. Its work needs nix, so it runs in the vm guest.
      settings.projects."firefly-engineering/toolbox" = {
        sandbox_devshell = [ "base" ];
        environment = "guest";
        needs = [ "nix" ];
        # Its own devshell is entered in the guest, which takes an impure evaluation (quartermaster#773).
        devenv = true;
      };
      # turnkey and devbox need nix too. turnkey's shell is a devenv one, as toolbox's.
      settings.projects."firefly-engineering/turnkey" = {
        environment = "guest";
        needs = [ "nix" ];
        devenv = true;
      };
      settings.projects."firefly-engineering/devbox" = {
        environment = "guest";
        needs = [ "nix" ];
      };
      # A reviewer reads each sandboxed run of quartermaster before it is published, against the
      # repo's ADRs as trunk has them (quartermaster ADR 0029). Rework stays off.
      settings.projects."firefly-engineering/quartermaster".stages.review = { };
      settings.projects."sigma/systems" = {
        path = "~/.config/nix";
        workspace = "nix";
      };
      # The key lives in this mac's Keychain (service quartermaster-linear-firefly-engineering), read without a prompt so bosun can run unattended.
      # agy confined holds only playpen's session phantom (quartermaster#459): this minter reads the
      # host's own `agy login`, outside the boundary. Homebrew's agy by path, for bosun's launchd PATH.
      # The agy harness names no account, so it draws on its kind's: `antigravity`.
      settings.account.antigravity = {
        model_minter = [
          "${pkgs.playpen}/bin/playpen-minter-agy"
          "--agy"
          "/opt/homebrew/bin/agy"
        ];
        github_minter = config.programs.quartermaster.worklog.settings.account.claude.github_minter;
      };
      # A Linux guest of Tart's per run, with nix inside (quartermaster ADR 0032), for what playpen
      # cannot contain. Its network is open: a weaker boundary than playpen. The key is made by
      # hand: `ssh-keygen -t ed25519 -N "" -f ~/.ssh/quartermaster-guest`.
      settings.environment.guest = {
        kind = "vm";
        base = "${pkgs.quartermaster-guest}#agent";
        ssh_key = "~/.ssh/quartermaster-guest";
        ssh_user = "devbox";
        memory_gb = 8;
        max = 1;
      };
      # The devshell a sandboxed run gets when its project has no flake (quartermaster#455): toolbox's
      # canned shells, picked by a marker file at the root of trunk; `base` when none matches.
      # `base` also joins every run, behind the project's own tools: a devshell with no git or jj
      # leaves its worker unable to commit (quartermaster#472).
      settings.sandbox_devshell =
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
      settings.linear.firefly-engineering.api_key_command = [
        "security"
        "find-generic-password"
        "-s"
        "quartermaster-linear-firefly-engineering"
        "-w"
      ];
      # tuicr ships in the toolbox's vcs-toolchain bundle; by store path, as agents' PATH may lack it.
      settings.review.command = [ "${pkgs.toolbox.vcs-toolchain}/bin/tuicr" ];
      # [tiers] became models and minimums (quartermaster ADR 0024): the list is weakest first, and a
      # tier runs on its minimum or any model above it, by which quota has headroom.
      settings.model = [
        {
          # The weakest: no tier reaches it unless its minimum names it.
          name = "claude-haiku";
          channels = [
            {
              harness = "claude";
              args = [
                "--model"
                "claude-haiku-5-5"
              ];
            }
          ];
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
          channels = [
            {
              harness = "claude";
              args = [
                "--model"
                "claude-sonnet-5-6"
              ];
            }
          ];
        }
        {
          # The model is stated: with none, a sandboxed claude takes Sonnet (its profile has no
          # login, so no plan) while the same binary on the host takes Opus.
          name = "claude-default";
          channels = [
            {
              harness = "claude";
              args = [
                "--model"
                "claude-opus-5-6"
              ];
            }
          ];
        }
      ];
      settings.tier_minimum = {
        default = "claude-default";
        design = "claude-sonnet";
        basic-implementation = "agy-default";
        refactoring = "agy-default";
      };
      # Surface a lapsing claude login before dispatch stalls on it (quartermaster docs/rituals.md).
      # jq by store path: bosun's launchd agent has no profile PATH.
      settings.rituals = [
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
    # Unattended dispatch and auto-merge (quartermaster docs/bosun.md). Inert until
    # settings name projects with `dispatch`/`auto_merge`.
    bosun = {
      enable = machine.features.mac;
      # Adaptive pace (launchd): the timer fires every probeInterval, mostly as a local-only probe;
      # a full tick runs on a wake, every activeInterval for activeHold after a change, else every
      # idleInterval. Seconds.
      probeInterval = 30;
      activeInterval = 60;
      idleInterval = 300;
      activeHold = 900;
      # claude comes from homebrew, which launchd's PATH lacks (the claude-login ritual calls it).
      # nix too: a sandboxed dispatch builds the project's devshell closure with it.
      extraPath = [
        "/opt/homebrew/bin"
        "/nix/var/nix/profiles/default/bin"
      ];
      # The same token command as the worklog's, so a hold and the dashboard read alike.
      settings.account.claude.token_command =
        config.programs.quartermaster.worklog.settings.account.claude.token_command;
      settings.dispatch = {
        max = 5;
        max_in_review = 10;
        # An event when a ready issue stays skipped this long for an unexpected reason.
        stale_after = "30m";
      };
      # Every unarchived firefly-engineering repo (owner wildcard), plus these sigma repos;
      # max is per repo, the [dispatch] max bounds the total.
      settings.projects =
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
          # turnkey is left out below, with its dispatch.
          (
            name:
            {
              dispatch.max = 3;
            }
            // lib.optionalAttrs (name == "firefly-engineering/*") { triage = true; }
          )
        // {
          # No unattended dispatch to turnkey until a vm run of it has been made by hand. An
          # explicit table wins over the wildcard whole, and this one opts into nothing.
          "firefly-engineering/turnkey" = { };
        };
    };
  };

  # Feed the claude account's usage to quartermaster's quota cache (bosun paces it, the dashboard
  # shows it). The account is `claude`: the claude harness sets none, so it defaults to its kind.
  # Backgrounded with output dropped, so a failing record never breaks or slows the status line.
  programs.claudeStatusline.segments = lib.mkIf config.programs.quartermaster.worklog.enable [
    {
      priority = 0;
      text = ''
        printf '%s' "$input" | ${lib.getExe config.programs.quartermaster.worklog.package} quota record --account claude >/dev/null 2>&1 &
      '';
    }
  ];
}
