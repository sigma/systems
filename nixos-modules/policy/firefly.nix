# Lets quartermaster, on another machine, send its sandboxed runs here through rex
# (the `machine` tables in home-modules/policy/firefly.nix).
{
  lib,
  machine,
  user,
  ...
}:
with lib;
{
  config = mkIf machine.features.firefly {
    # The module, not the bare package: it also installs playpen's floor in the system
    # generation, without which playpen refuses every launch on NixOS (playpen's ADR 0023).
    # quartermaster passes each run its own policy, so the system one stays empty.
    programs.playpen = {
      enable = true;
      policy.version = 1;
    };

    # Antigravity CLI (`agy`), for the runs quartermaster sends here. They work on playpen's
    # session phantom, so it needs no login on this machine.
    user.programs.agents.antigravity-cli.enable = true;

    # The machine's `workspace_root`. Not under a cleaned path: runs' checkouts live there.
    # Each missing parent needs a rule of its own, or tmpfiles makes it root's; `:` leaves one that
    # is already there as it is.
    systemd.tmpfiles.rules =
      map (dir: "d /home/${user.login}/${dir} :0755 :${user.login} :users -") [
        ".local"
        ".local/share"
        ".local/share/quartermaster"
      ]
      ++ [
        "d /home/${user.login}/.local/share/quartermaster/workspaces 0755 ${user.login} users -"
      ];
  };
}
