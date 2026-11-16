# ~/.cargo/config.toml. No build.target-dir: a target dir shared across
# checkouts lets parallel jj workspaces run each other's test binaries
# (https://github.com/sigma/integral/issues/647). Each checkout builds into its
# own target/; sccache keeps fresh workspaces warm by caching dependency crates.
{ pkgs, config, ... }:
{
  inherit (config.features.dev) enable;
  # cargo itself comes from the fenix toolchain in ../../content/dev.nix.
  package = null;
  settings.build.rustc-wrapper = "${pkgs.sccache}/bin/sccache";
}
