{
  lib,
  machine,
  ...
}:
with lib;
{
  config = mkIf machine.features.firefly {
    programs.windowManager.workspaces = mkBefore [
      {
        name = "P"; # Projects
        display = "main";
      }
    ];
    programs.windowManager.windowRules = mkBefore [
      {
        appId = "com.linear";
        layout = "tiling";
        workspace = "P";
      }
      {
        # Chrome suffixes the "firefly" profile's window title with "(firefly)".
        appId = "com.google.Chrome";
        layout = "tiling";
        windowTitleRegexSubstring = ".*\\(firefly\\)$";
        workspace = "W";
      }
    ];

    # Antigravity CLI (`agy`), a policy-gated roster agent (see
    # home-modules/agents.nix); it shares the same skill set as Claude Code.
    user.programs.agents.antigravity-cli.enable = true;

    homebrew.casks = [
      "linear"
      "notion"
      "notion-cli" # official Notion CLI, provides the `ntn` binary
      "notion-calendar"
      "slack"
    ];
  };
}
