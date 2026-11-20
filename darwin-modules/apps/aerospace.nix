{
  config,
  lib,
  pkgs,
  ...
}:
with lib;
let
  cfg = config.programs.aerospace;
  wm = config.programs.windowManager;
in
{
  options.programs.aerospace = {
    enable = mkEnableOption "Aerospace";

    autostart = mkOption {
      type = types.bool;
      default = wm.backend == "aerospace";
      description = "Autostart Aerospace at login";
    };

    borders = mkOption {
      type = types.bool;
      default = true;
      description = "Enable borders";
    };
  };

  config = mkIf cfg.enable {
    homebrew = {
      taps = [
        "nikitabobko/tap"
      ]
      ++ optionals cfg.borders [
        "FelixKratz/formulae"
      ];
      brews = optionals cfg.borders [
        "FelixKratz/formulae/borders"
      ];
      casks = [
        "nikitabobko/tap/aerospace"
      ];
    };

    user.home.file.".aerospace.toml".text = import ./aerospace/config.nix {
      inherit lib pkgs;
      inherit (cfg) autostart borders;
      inherit (wm) workspaces windowRules;
      bordersBinary = "${config.homebrew.prefix}/bin/borders";
    };
  };
}
