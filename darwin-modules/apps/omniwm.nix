{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.programs.omniwm;
  wm = config.programs.windowManager;
  defaultBase = ./omniwm/base.toml;
in
{
  options.programs.omniwm = {
    enable = mkEnableOption "OmniWM";

    autostart = mkOption {
      type = types.bool;
      default = wm.backend == "omniwm";
      description = "Autostart OmniWM at login";
    };

    pinnedDisplays = mkOption {
      type = types.attrsOf (types.attrsOf types.str);
      default = { };
      example = {
        "1" = {
          name = "LG SDQHD";
          displayUUID = "3BFAFE82-945D-4DD3-8509-13EB8F3FEAD6";
        };
      };
      description = ''
        Pin a numbered workspace to one display (OmniWM `specificDisplay`
        output: `name` plus `displayUUID`, since a name alone cannot match).
        Unlisted numbered workspaces follow the main/secondary/tertiary roles.
        A disconnected display falls back to the nearest connected one.
      '';
    };

    baseSettings = mkOption {
      type = types.nullOr types.path;
      default = if builtins.pathExists defaultBase then defaultBase else null;
      description = ''
        Complete settings.toml written by OmniWM itself (its schema is strict:
        one missing key rejects the file). Our workspaces, rules and hotkeys
        are merged on top. When null, no settings file is managed.
      '';
    };
  };

  config = mkIf cfg.enable {
    # Cask, not nixpkgs: a stable app path keeps the Accessibility and Input
    # Monitoring grants across upgrades.
    homebrew.casks = [ "omniwm" ];

    # OmniWM's login item is macOS-managed, not in settings.toml.
    launchd.user.agents.omniwm = mkIf cfg.autostart {
      serviceConfig = {
        ProgramArguments = [
          "/usr/bin/open"
          "-a"
          "OmniWM"
        ];
        RunAtLoad = true;
      };
    };

    warnings = optional (cfg.autostart && cfg.baseSettings == null) ''
      programs.omniwm: no darwin-modules/apps/omniwm/base.toml yet, so OmniWM
      runs with its own defaults (no Hyper bindings). Launch it once and copy
      ~/.config/omniwm/settings.toml there.
    '';

    user.xdg.configFile."omniwm/settings.toml" = mkIf (cfg.baseSettings != null) {
      source =
        let
          base = builtins.fromTOML (builtins.readFile cfg.baseSettings);
          ours = import ./omniwm/config.nix {
            inherit lib;
            inherit (cfg) pinnedDisplays;
            inherit (wm) workspaces windowRules;
          };
        in
        (pkgs.formats.toml { }).generate "omniwm-settings.toml" (
          recursiveUpdate base ours
          // {
            # Keep OmniWM's built-in min-size rules; ours add placement.
            appRules = base.appRules or [ ] ++ ours.appRules;
          }
        );
    };
  };
}
