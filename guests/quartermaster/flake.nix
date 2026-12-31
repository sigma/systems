# The guest of quartermaster's `vm` environment (home-modules/programs/quartermaster.nix).
# Its lock must pin the same quartermaster as this repo's: overlays/default.nix checks it.
{
  inputs.quartermaster.url = "github:firefly-engineering/quartermaster";
  # For Claude Code alone: rex sees an agent through the status it reports (OSC 7501), which the
  # release quartermaster's own nixpkgs holds does not send. `nix flake update claude` moves it.
  inputs.claude.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { quartermaster, claude, ... }:
    let
      # The harness the guest's agents run.
      unstable = import claude {
        system = "aarch64-linux";
        config.allowUnfree = true;
      };
    in
    {
      nixosConfigurations.agent = quartermaster.lib.mkGuest {
        sshUser = "devbox"; # the environment's `ssh_user`
        modules = [
          {
            networking.hostName = "agent";
            system.stateVersion = "26.05";
            environment.systemPackages = [ unstable.claude-code ];
            # Else a devshell built on toolbox or turnkey compiles in the guest what CI has built.
            nix.settings.substituters = [
              "https://firefly-toolbox.cachix.org"
              "https://firefly-turnkey.cachix.org"
              "https://nix-cache.firefly.engineering"
            ];
            nix.settings.trusted-public-keys = [
              "firefly-toolbox.cachix.org-1:4RgCoc0+CS7QhRarG109VmWlnlYi+rQ5JYrCsRP5aK8="
              "firefly-turnkey.cachix.org-1:zuJsRFMBLYuz9IyQQ+XId96P3DCuBkHvuQlI4gggXNE="
              "nix-cache.firefly.engineering-1:1fSDm8pYmZv1D3Lh01rjH98hF1cXShcpRJwyLa2FDLQ="
            ];
          }
        ];
      };
    };
}
