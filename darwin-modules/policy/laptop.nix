{ lib, machine, ... }:
with lib;
{
  config = mkIf machine.features.laptop {
    # This accounts for my docking stations.
    # Home config (laptop closed):
    # - main monitor is Dell
    # - secondary monitor is LG
    # Home config (laptop open):
    # - main monitor is Dell
    # - secondary monitor is LG
    # - built-in monitor is the laptop screen
    # Nook config (laptop always open):
    # - main monitor is the laptop screen
    # - secondary monitor is the Thunderbolt display
    # Travel config (laptop + zenscreen):
    # - main monitor is the laptop screen
    # - secondary monitor is the zenscreen
    # Mobile config (laptop only):
    # - main monitor is the laptop screen
    programs.windowManager.monitors =
      let
        zenscreen = "ASUS MB16AC";
        lg = "LG SDQHD";
        apple = "Thunderbolt Display";
        force_side = [
          apple
          zenscreen
          "built-in"
          "secondary"
          "main"
        ];
      in
      {
        browser = "main";
        chat = force_side;
        # use the vertical monitor for coding if it's there
        editor = [
          lg
          "main"
        ];
        music = "main";
        notes = force_side;
        terminal = [
          "built-in"
          "main"
        ];
      };

    # Home dock: workspace 1 on the LG, 2 on the Dell (UUIDs as OmniWM
    # records them; elsewhere these fall back to the nearest display).
    programs.omniwm.pinnedDisplays = {
      "1" = {
        name = "LG SDQHD";
        displayUUID = "3BFAFE82-945D-4DD3-8509-13EB8F3FEAD6";
      };
      "2" = {
        name = "DELL U3219Q";
        displayUUID = "607FFFEC-78F5-4315-B0F4-F7485F2361AD";
      };
    };

    programs.kanata = {
      enable = mkForce true;

      # Include-list: only these devices are intercepted; QMK docking-
      # station keyboards (Keychron Q1 Max, Massdrop CTRL, Keychron
      # Wireless Link) are not listed and pass through untouched.
      devices = [
        "Apple Internal Keyboard / Trackpad"
        # Kinesis Savant Elite2 pedal; must be reflashed to emit
        # F20/F21/F22 from left/right/middle (kanata cannot grab the
        # default mouse-button HID events).
        "Kinesis Savant Elite2"
      ];

      mods = {
        swapAltCmd = true;
        hyperFromLctl = true;
        # Right option → Hyper+Shift (Ctrl+Alt+Cmd+Shift).
        rOptHyper = true;
        capsEscCtrl = true;
        enterRctrl = true;
        shiftParens = true;
        bracketChords = true;
        # Media keys natively, fn+F-key for plain F1-F12.
        # Subsumes fnDndHack (F6 emits the real DND code).
        mediaKeys = true;
        # Fn+Esc → flip into a pass-through layer for guest use.
        stockToggle = true;
      };

      # 80ms (default) mistriggered on "xc" bigrams (e.g. "exception")
      # and "./" sequences. 30ms requires a near-simultaneous press
      # for the chord to register, which rules out rolling typing.
      timing.chordMs = 30;

      pedal = {
        left = "f18"; # paired with macOS Dictation Shortcut = F18
        right = "ret";
        middle = "lmet";
      };
    };
  };
}
