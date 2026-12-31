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
  # Reads this mac's Keychain, outside the boundary: a read-only GitHub token per service.
  githubMinter =
    service:
    pkgs.writeShellScript "mint-gh-read-only" ''
      set -euo pipefail
      cat >/dev/null # playpen's request, unused: one token serves every route
      /usr/bin/security find-generic-password -s ${service} -w \
        | ${pkgs.jq}/bin/jq -Rc '{token: ., expires_at: (now + 3600 | todate)}'
    '';
  # The usage endpoint's token (quartermaster#393): a host login's, read-only and never
  # refreshed (a refresh would rotate Claude Code's own login). The minter fails on a lapsed
  # token, so quartermaster falls back to the last kept reading until `claude` runs again.
  usageToken =
    args:
    pkgs.writeShellScript "claude-usage-token" ''
      set -euo pipefail
      printf '%s' '{"version":1,"route":{"host":"api.anthropic.com","path_prefix":"/"},"scope":null}' \
        | ${pkgs.playpen}/bin/playpen-minter-anthropic host-login ${args} \
        | ${pkgs.jq}/bin/jq -er .token
    '';

  # The kind's own account, named `claude`, is the default login. Any other name is a
  # `programs.agents.claude-code.endpoints` entry, drawing on a reserved account of its own.
  accounts = config.programs.quartermaster.claudeAccounts;
  others = lib.remove "claude" accounts;
  harnessName = name: if name == "claude" then name else "claude-${name}";
  suffix = name: lib.optionalString (name != "claude") "-${name}";
  configDir = name: config.programs.agents.claude-code.endpoints.${name}.env.CLAUDE_CONFIG_DIR;
  # Claude Code names its Keychain item after a hash of a non-default config dir.
  hostLogin =
    name:
    lib.optionalString (name != "claude")
      "--service 'Claude Code-credentials-${
        builtins.substring 0 8 (builtins.hashString "sha256" (configDir name))
      }'";

  claudeHarness = name: {
    kind = "claude";
    # Unsandboxed agents (session dispatches, spawned sends) run my usual claude: the wrapper
    # that adds the plugin directories, so they have the worklog tools (quartermaster#532).
    # By its profile path, not its store path: the wrapper holds the worklog MCP server's
    # arguments, which name this very file, so the store path would be a cycle.
    command = "${config.home.profileDirectory}/bin/${harnessName name}";
    # Sandboxed launches take Homebrew's binary, by path: playpen grants a run its program,
    # not what a wrapper execs.
    sandbox_command = "/opt/homebrew/bin/claude";
    # The profile inside has none of my settings, so the permission mode comes from here, for
    # sandboxed launches only. Skipping permissions leaves the dangerous-rm check asking, with
    # no countdown for a background subagent: an unattended run then hangs on a dialog. Deny it
    # instead, so the agent rewrites the command and goes on.
    sandbox_args = [
      "--dangerously-skip-permissions"
      "--settings"
      (builtins.toJSON { permissions.denyInsteadOfPrompting = true; })
    ];
    sandbox_toolchain = xcodeGrants;
  };
in
{
  options.programs.quartermaster.claudeAccounts = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      Claude accounts for quartermaster to run work on, each as a harness. `claude` is the default
      login; any other name is a `programs.agents.claude-code.endpoints` entry, reserved to the
      projects whose `accounts` lists it. Each needs two hand-made Keychain items:
      `playpen-anthropic-setup-token[-<name>]` (`claude setup-token` piped to
      `playpen-minter-anthropic store`) and `quartermaster-sandbox-github-ro[-<name>]`
      (a read-only GitHub token).
    '';
  };

  config.programs.quartermaster = {
    worklog = {
      # The vault lives on the macs.
      enable = machine.features.mac;
      settings.vault.repo = "~/src/github.com/${user.githubHandle}/worklog";
      # The sandbox for unattended runs (quartermaster ADR 0025). By store path: bosun's launchd
      # agent has no profile PATH. The minters run outside the boundary on every launch and read
      # this mac's Keychain; what they read never enters a sandbox.
      settings.playpen.command = "${pkgs.playpen}/bin/playpen";
      settings.harness = lib.listToAttrs (
        map (
          name:
          lib.nameValuePair (harnessName name) (
            claudeHarness name // lib.optionalAttrs (name != "claude") { account = name; }
          )
        ) accounts
      );
      settings.account = lib.genAttrs accounts (
        name:
        {
          model_minter = [
            "${pkgs.playpen}/bin/playpen-minter-anthropic"
            "setup-token"
          ]
          ++ lib.optionals (name != "claude") [
            "--service"
            "playpen-anthropic-setup-token${suffix name}"
          ];
          github_minter = [ (githubMinter "quartermaster-sandbox-github-ro${suffix name}") ];
          token_command = [ (usageToken (hostLogin name)) ];
        }
        // lib.optionalAttrs (name != "claude") { reserved = true; }
      );
      # Every run is sandboxed: in playpen, unless its project or owner names another environment.
      settings.environment.box.kind = "playpen";
      settings.projects.environment = "box";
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
      settings.account = lib.genAttrs accounts (name: {
        inherit (config.programs.quartermaster.worklog.settings.account.${name}) token_command;
      });
      settings.dispatch = {
        max = 5;
        max_in_review = 10;
        # An event when a ready issue stays skipped this long for an unexpected reason.
        stale_after = "30m";
      };
    };
  };

  # Feed each claude account's usage to quartermaster's quota cache (bosun paces it, the dashboard
  # shows it). A harness with no `account` draws on its kind's: `claude`.
  # Backgrounded with output dropped, so a failing record never breaks or slows the status line.
  config.programs.claudeStatusline.segments =
    lib.mkIf (config.programs.quartermaster.worklog.enable && accounts != [ ])
      [
        {
          priority = 0;
          text = ''
            account=claude
            ${lib.concatMapStrings (name: ''
              [ "''${CLAUDE_CONFIG_DIR:-}" != ${lib.escapeShellArg (configDir name)} ] || account=${name}
            '') others}
            printf '%s' "$input" | ${lib.getExe config.programs.quartermaster.worklog.package} quota record --account "$account" >/dev/null 2>&1 &
          '';
        }
      ];
}
