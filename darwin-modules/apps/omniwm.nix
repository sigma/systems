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
  ours = import ./omniwm/config.nix {
    inherit lib;
    inherit (cfg) pinnedDisplays;
    inherit (wm) workspaces windowRules;
  };
  toLua = generators.toLua { };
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

  };

  config = mkIf cfg.enable {
    # Cask, not nixpkgs: a stable app path keeps the Accessibility and Input
    # Monitoring grants across upgrades.
    homebrew.casks = [ "omniwm" ];

    # OmniWM's login item is macOS-managed, not in settings.luau.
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

    # OmniWM >= 0.9 reads Luau. Omitted settings keep their defaults, but a
    # list we supply replaces the default list.
    # Copied, not linked: OmniWM writes UI toggles (Keep Awake, …) back to
    # this file, which a read-only store symlink refuses. Each activation
    # resets it to the generated content.
    user.home.activation.omniwmSettings =
      let
        settingsFile = pkgs.writeText "omniwm-settings.luau" "return ${toLua ours.settings}\n";
      in
      # A raw DAG entry: lib.hm (entryAfter) only exists inside home-manager modules.
      {
        after = [ "linkGeneration" ];
        before = [ ];
        data = ''
          run install -D -m 644 ${settingsFile} "$HOME/.config/omniwm/settings.luau"
        '';
      };

    # Rules go in init.luau so OmniWM's default appRules (minimum sizes for
    # Chrome, Ghostty, …) stay in effect alongside ours.
    user.xdg.configFile."omniwm/init.luau".text = concatMapStrings (
      rule: "omniwm.rule ${toLua rule}\n"
    ) ours.rules;
  };
}
