{
  lib,
  user,
  machine,
  ...
}:
with lib;
let
  inherit (import ./lib.nix { inherit lib user; }) mkWorkScopes;
in
{
  config = mkIf machine.features.azentic (mkWorkScopes {
    name = "azentic";
    emailSuffix = "@azentic.com";
    githubOrgs = [
      "azenticdev"
    ];
  });
}
