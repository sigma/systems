# Policy modules, each gated internally on its machine feature.
{
  imports = [
    ./arbora.nix # machine.features.arbora
    ./azentic.nix # machine.features.azentic
    ./devbox.nix # machine.features.devbox
    ./firefly.nix # machine.features.firefly
  ];
}
