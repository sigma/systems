{
  config,
  lib,
  machine,
  ...
}:
let
  cfg = config.programs.windowManager;
in
{
  programs = {
    aerospace.enable = true;
    omniwm.enable = true;

    windowManager = {
      workspaces = with cfg.monitors; [
        # Numbered workspaces are floating
        { name = "1"; }
        { name = "2"; }
        { name = "3"; }
        { name = "4"; }
        { name = "5"; }
        { name = "6"; }
        { name = "7"; }
        { name = "8"; }
        # Named workspaces are assigned to displays
        {
          name = "B";
          display = browser;
        }
        {
          name = "C";
          display = chat;
        }
        {
          name = "E";
          display = editor;
        }
        {
          name = "M";
          display = music;
        }
        {
          name = "N";
          display = notes;
        }
        {
          name = "T";
          display = terminal;
        }
      ];
      windowRules = [
        # Finder
        {
          appId = "com.apple.finder";
          windowTitleRegexSubstring = "Timeline Controls";
          layout = "floating";
        }

        {
          appId = "com.apple.finder";
          layout = "tiling";
        }
        # Terminals
        {
          appId = "com.github.wez.wezterm";
          layout = "tiling";
          workspace = "T";
        }
        {
          appNameRegexSubstring = "wezterm-gui";
          layout = "tiling";
          workspace = "T";
        }
        {
          appId = "com.googlecode.iterm2";
          layout = "tiling";
          workspace = "T";
        }
        # Camera Hub phantom window
        {
          appId = "com.elgato.CameraHub";
          layout = "floating";
          windowTitleRegexSubstring = "^$";
        }
        # Browser
        {
          appId = "com.google.Chrome";
          layout = "floating";
          windowTitleRegexSubstring = "^$";
        }
        {
          appId = "com.google.Chrome";
          layout = "tiling";
          workspace = "B";
        }
        # Editors
        {
          appId = "com.mitchellh.ghostty";
          layout = "tiling";
          workspace = "E";
        }
        {
          appNameRegexSubstring = "Cursor";
          layout = "tiling";
          workspace = "E";
        }
        {
          appId = "com.microsoft.VSCode";
          layout = "tiling";
          workspace = "E";
        }
        {
          appId = "dev.zed.Zed";
          layout = "tiling";
          workspace = "E";
        }
        {
          appId = "dev.zed.Zed-Nightly";
          layout = "tiling";
          workspace = "E";
        }
        {
          appId = "org.gnu.Emacs";
          layout = "floating";
          windowTitleRegexSubstring = "^posframe.*";
        }
        {
          appId = "org.gnu.Emacs";
          layout = "tiling";
          workspace = "E";
        }
        {
          appId = "com.superlogical.rex";
          layout = "tiling";
          workspace = "E";
        }
        # Notes
        {
          appId = "md.obsidian";
          layout = "tiling";
          workspace = "N";
        }
        {
          appId = "notion.id";
          layout = "floating";
          windowTitleRegexSubstring = "Tab Preview";
        }
        {
          appId = "notion.id";
          layout = "tiling";
          workspace = "N";
        }
        # Chat
        {
          appId = "com.tinyspeck.slackmacgap";
          layout = "tiling";
          workspace = "C";
        }
        {
          appId = "net.whatsapp.WhatsApp";
          layout = "tiling";
          workspace = "C";
        }
        {
          # Chrome web app: matched by name, not its opaque web-app bundle id.
          appNameRegexSubstring = "^Google Chat$";
          layout = "tiling";
          workspace = "C";
        }
        {
          appId = "xyz.block.buzz.app";
          layout = "tiling";
          workspace = "C";
        }
        {
          appId = "com.hnc.Discord";
          layout = "tiling";
          workspace = "C";
        }
        # Misc
        {
          appId = "com.apple.systempreferences";
          layout = "floating";
        }
      ];
    };
  };
}
