# ~/.gemini/GEMINI.md — agy's global rules, kept in this repo (rules.md).
# Same shape as ~/.claude/CLAUDE.md (../claude): an out-of-store symlink into the
# checkout on nix-checkout hosts, so live edits land in the repo; a store copy elsewhere.
{
  config,
  lib,
  machine,
  ...
}:
{
  config = lib.mkIf config.programs.agents.antigravity-cli.installed {
    home.file.".gemini/GEMINI.md" = {
      source =
        if machine.features.nix-checkout then
          config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/nix/home-modules/agy/rules.md"
        else
          ./rules.md;
      # Replaces the empty, unmanaged file agy created.
      force = true;
    };
  };
}
