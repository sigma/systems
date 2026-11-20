# Window-manager-neutral workspace and rule data, rendered by both
# AeroSpace (aerospace.nix) and OmniWM (omniwm.nix). Only `backend` runs at
# login: OmniWM refuses to manage windows while AeroSpace is running.
{
  lib,
  machine,
  ...
}:
with lib;
let
  monitorType = types.either types.str (types.listOf types.str);

  workspaceType = types.submodule {
    options = {
      name = mkOption {
        type = types.str;
        description = "Name of the workspace";
      };
      display = mkOption {
        type = types.nullOr monitorType;
        default = null;
        description = "Display the workspace is connected to";
      };
    };
  };

  windowRuleType = types.submodule {
    options = {
      appId = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Application ID to match";
      };
      appNameRegexSubstring = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Application name regex substring to match";
      };
      windowTitleRegexSubstring = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Window title regex substring to match";
      };
      workspace = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Workspace to move the window to";
      };
      layout = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "Layout to apply to the window";
      };
    };
  };
in
{
  options.programs.windowManager = {
    backend = mkOption {
      type = types.enum [
        "aerospace"
        "omniwm"
      ];
      default = if machine.features.omniwm then "omniwm" else "aerospace";
      description = "Window manager started at login. Both stay installed.";
    };

    monitors = mkOption {
      type = types.attrsOf monitorType;
      default =
        let
          main = "main";
          aux = if machine.features.laptop then "built-in" else main;
        in
        {
          browser = main;
          chat = aux;
          editor = main;
          music = main;
          notes = aux;
          terminal = aux;
        };
      description = "Symbolic names for monitors to use";
    };

    workspaces = mkOption {
      type = types.listOf workspaceType;
      default = [ ];
      description = "List of workspaces defined for this configuration";
    };

    windowRules = mkOption {
      type = types.listOf windowRuleType;
      default = [ ];
      description = "List of window rules for automatic window management";
    };
  };
}
