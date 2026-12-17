# `dev` content feature: software development toolchain (see CONTEXT.md).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  lp = pkgs.master.leanPackages;
  # Lean with nixpkgs' library set, for standalone files (`lean-nix foo.lean`
  # with `import Mathlib`). Scoped to this command: a global LEAN_PATH would
  # feed these 4.35 .oleans to every elan-selected toolchain.
  lean-nix = pkgs.writeShellScriptBin "lean-nix" ''
    export LEAN_PATH=${
      lib.makeSearchPath ".lake/build/lib/lean" (
        with lp;
        [
          mathlib
          batteries
          aesop
          Qq
          plausible
          proofwidgets
          importGraph
          LeanSearchClient
          Cli
        ]
      )
    }''${LEAN_PATH:+:$LEAN_PATH}
    exec ${lp.lean4}/bin/lean "$@"
  '';
in
lib.mkIf config.features.dev.enable {
  home.packages = with pkgs; [
    # LLM tooling bundle from the toolbox: qmd, openspec, agentmemory,
    # aperture and caveman-proxy (run as a service by ../programs/caveman-proxy.nix).
    # Its skills are linked by ../settings/programs/agentSkills.nix.
    toolbox.llm-toolchain

    # build tools
    circleci-cli
    goreleaser
    ninja
    master.buck2
    bump2version
    mprocs
    parallel

    # git
    git-review
    pre-commit
    local.prs
    tig

    # languages
    go
    python3
    # elan's lean/lake follow each project's lean-toolchain.
    master.elan
    lean-nix
    poetry
    black
    (fenix.complete.withComponents [
      "cargo"
      "clippy"
      "rust-src"
      "rustc"
      "rustfmt"
    ])
    rust-analyzer-nightly

    # nix tools
    statix
    comma
    master.devenv
    fh
    master.nix-inspect
    nh
  ];
}
