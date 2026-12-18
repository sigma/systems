# programs.quartermaster → the worklog tool and ~/.config/quartermaster/worklog.toml.
# Its MCP server is registered in claude-code.nix, its skill in agentSkills.nix.
# Projects are found by convention, not listed here (quartermaster#56).
{
  machine,
  pkgs,
  user,
  ...
}:
{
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
  };
}
