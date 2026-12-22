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
          # Homebrew's binary, by path. bosun's PATH finds the profile's claude first, a bash wrapper
          # that adds plugin directories: playpen grants a run its program, not what a wrapper execs.
          command = "/opt/homebrew/bin/claude";
          # Every fresh dispatch runs inside playpen (quartermaster ADR 0025). The profile inside has
          # none of my settings, so the permission mode comes from here, for sandboxed launches only.
          sandbox = "playpen";
          sandbox_args = [ "--dangerously-skip-permissions" ];
        };
        # Google AI Pro: agy's default (Gemini) model.
        agy = {
          kind = "antigravity";
          command = "agy";
          # Sandboxed as claude is, on playpen's session phantom (quartermaster#459). Homebrew's
          # `agy` is a launcher: its real binary lives in the Caskroom, granted read-only.
          sandbox = "playpen";
          sandbox_args = [ "--dangerously-skip-permissions" ];
          sandbox_toolchain = [ "/opt/homebrew/Caskroom/antigravity-cli" ];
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
      };
      # This checkout is off the <root>/<owner>/<repo> convention; `to=nix` sends land here.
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
      # The devshell a sandboxed run gets when its project has no flake (quartermaster#455): toolbox's
      # canned shells, picked by a marker file at the root of trunk; `base` when none matches.
      settings.sandbox_devshell =
        lib.mapAttrs
          (name: markers: {
            flake = "github:firefly-engineering/toolbox#${name}";
            inherit markers;
          })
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
          name = "claude-default";
          channels = [ { harness = "claude"; } ];
        }
      ];
      settings.tier_minimum = {
        default = "claude-default";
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
      interval = 300;
      # claude comes from homebrew, which launchd's PATH lacks (the claude-login ritual calls it).
      # nix too: a sandboxed dispatch builds the project's devshell closure with it.
      extraPath = [
        "/opt/homebrew/bin"
        "/nix/var/nix/profiles/default/bin"
      ];
      settings.dispatch = {
        max = 5;
        max_in_review = 10;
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
          (_: {
            dispatch.max = 3;
          });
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
