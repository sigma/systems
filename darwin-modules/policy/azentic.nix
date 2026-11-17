{
  lib,
  machine,
  ...
}:
with lib;
{
  config = mkIf machine.features.azentic {
    programs.onepassword.enable = true;

    homebrew.casks = [
      "slack"
    ];
  };
}
