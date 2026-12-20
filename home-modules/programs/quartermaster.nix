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
        claude.kind = "claude";
        # Google AI Pro: agy's default (Gemini) model; pool is the `agy usage --json` group bosun paces.
        agy = {
          kind = "antigravity";
          command = "agy";
          pool = "Gemini Models";
          # A fresh dispatch adds its checkout to agy's trustedWorkspaces, so agy doesn't stall on the
          # folder-trust prompt; refresh removes it with the checkout.
          trust_file = "~/.gemini/antigravity-cli/settings.json";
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
      # tuicr ships in the toolbox's vcs-toolchain bundle; by store path, as agents' PATH may lack it.
      settings.review.command = [ "${pkgs.toolbox.vcs-toolchain}/bin/tuicr" ];
      settings.tiers = {
        default = "claude";
        basic-implementation = "agy";
        refactoring = "agy";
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
      extraPath = [ "/opt/homebrew/bin" ];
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
