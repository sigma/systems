{
  inputs,
  config,
  ...
}:
[
  # Add stable and master package sets for convenience,
  # and x86 variants (for rosetta) for darwin on ARM.
  (import ./pkgsets.nix { inherit inputs config; })

  # community overlays
  inputs.emacs.overlay
  inputs.fenix.overlays.default
  inputs.vscode-extensions.overlays.default

  # utils overlay
  inputs.devshell.overlays.default

  # my overlays
  inputs.maschine-hacks.overlays.default

  # for packages from inputs that don't come with an overlay
  # example: pkg = inputs.FOO.packages.${final.stdenv.system}.default;
  (final: prev: {
    inherit (inputs.home-manager.packages.${final.stdenv.system}) home-manager;
    playpen = inputs.playpen.packages.${final.stdenv.system}.playpen;
    quartermaster-skills = inputs.quartermaster.packages.${final.stdenv.system}.skills;
    zed-editor = inputs.zed.packages.${final.stdenv.system}.default;
    # The flake of quartermaster's `vm` environment guest, with its own lock: the guest must be made
    # by the same quartermaster as the worklog that installs it.
    quartermaster-guest =
      let
        lock = builtins.fromJSON (builtins.readFile ../guests/quartermaster/flake.lock);
      in
      final.lib.throwIf (lock.nodes.quartermaster.locked.rev != inputs.quartermaster.rev) ''
        guests/quartermaster pins another quartermaster than the flake. Run:
        nix flake lock ./guests/quartermaster --override-input quartermaster github:firefly-engineering/quartermaster/${inputs.quartermaster.rev}
      '' ../guests/quartermaster;
    # Claude Code on Linux, packaged as in the nixpkgs the guest's lock pins, so the hosts and the
    # guest run one version. `nix flake update claude --flake ./guests/quartermaster` moves both.
    claude-code =
      let
        lock = builtins.fromJSON (builtins.readFile ../guests/quartermaster/flake.lock);
        nixpkgs = builtins.fetchTree lock.nodes.${lock.nodes.root.inputs.claude}.locked;
      in
      final.callPackage "${nixpkgs}/pkgs/by-name/cl/claude-code/package.nix" { };
  })

  inputs.noctalia.overlays.default

  # packages hacks
  (import ./pkg)
]
