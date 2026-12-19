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
  bosun = config.programs.quartermaster.bosun;
in
{
  programs.quartermaster = {
    worklog = {
      # The vault lives on the macs.
      enable = machine.features.mac;
      settings.vault.repo = "~/src/github.com/${user.githubHandle}/worklog";
      # A personal routing choice, not quartermaster's default: stated in full so upstream default changes can't move it.
      settings.harness = {
        claude.kind = "claude";
        glm = {
          kind = "omp";
          args = [
            "--model"
            "zai/glm-5.3"
          ];
        };
      };
      # This checkout is off the <root>/<owner>/<repo> convention; `to=nix` sends land here.
      settings.projects."sigma/systems" = {
        path = "~/.config/nix";
        workspace = "nix";
      };
      # The key lives in this mac's Keychain (service quartermaster-linear-firefly-engineering), read without a prompt so bosun can run unattended.
      settings.linear.firefly-engineering.api_key_command = [
        "security"
        "find-generic-password"
        "-s"
        "quartermaster-linear-firefly-engineering"
        "-w"
      ];
      settings.tiers = {
        default = "claude";
        basic-implementation = "glm";
        refactoring = "glm";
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
      # launchd's PATH has no worklog. shortcut: drop once the module sets it (firefly-engineering/quartermaster#265).
      settings.worklog.command = lib.getExe config.programs.quartermaster.worklog.package;
      settings.dispatch = {
        max = 3;
        max_in_review = 3;
      };
      # shortcut: tier until tierless dispatch (quartermaster#267); complex-implementation is
      # unlisted in [tiers], so it routes to default = claude. Org-wide coverage waits on quartermaster#266.
      settings.projects =
        lib.genAttrs [ "firefly-engineering/quartermaster" "firefly-engineering/playpen" ]
          (_: {
            dispatch = {
              tier = "complex-implementation";
              max = 1;
            };
          });
    };
  };

  # launchd's PATH lacks the profile, so the claude-login check cannot find claude and bosun
  # would hold the claude harness. shortcut: drop once the module sets it (firefly-engineering/quartermaster#265).
  launchd.agents.bosun.config.EnvironmentVariables.PATH =
    lib.mkIf (bosun.enable && pkgs.stdenv.isDarwin)
      (
        lib.concatStringsSep ":" [
          "${config.home.profileDirectory}/bin"
          "/opt/homebrew/bin"
          "/usr/bin"
          "/bin"
          "/usr/sbin"
          "/sbin"
        ]
      );
}
