{
  lib,
  machine,
  ...
}:
{
  imports = [
    ./1password.nix
    ./aerospace.nix
    ./agents.nix
    ./alfred.nix
    ./antigravity.nix
    ./chrome.nix
    ./cursor.nix
    ./kanata
    ./karabiner.nix
    ./kurtosis.nix
    ./lm-studio.nix
    ./omniwm.nix
    ./secretive.nix
    ./window-manager.nix

    ./settings
  ];

  homebrew.global.brewfile = true;

  homebrew.taps = [
    "openai/tools"
    "oven-sh/bun"
  ];

  homebrew.brews = [
    "jj"
    "libusb"
    "oven-sh/bun/bun"

    # Tart (devbox hypervisor) comes from upstream's own tap, not nixpkgs: macOS
    # App Management denies the nix daemon the flag change on a signed tart.app,
    # and `tart run --net-softnet*` needs a setuid softnet, impossible in the store.
    # softnet is listed, and first, because Homebrew refuses a dependency from a
    # tap it does not trust, and only listed formulae are trusted.
    "openai/tools/softnet"
    "openai/tools/tart"
  ]
  ++ lib.optionals machine.features.work [
    "container"
  ];

  homebrew.casks = [
    "calibre"
    "elgato-stream-deck"
    "ghostty"
    "iina"
    "jordanbaird-ice"
    "localsend"
    "obsidian"
    "openusage"
    "soundsource"
    "transnomino"
    "whatsapp"
    "yubico-authenticator"
    "fuse-t"
  ];
}
