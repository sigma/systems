# Determinate Nix logs activity types that released nom rejects, one parse error per line
# (https://github.com/maralorn/nix-output-monitor/issues/320). nixpkgs master patches it.
# An overlay, so nh's own reference follows. Drop once the main nixpkgs pin has the patch.
final: prev: { inherit (final.master) nix-output-monitor; }
