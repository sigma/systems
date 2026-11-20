let
  # Helper to reduce builder config boilerplate.
  # Darwin hosts typically use maxJobs=8, sshUser="yann".
  # Linux/NixOS hosts use maxJobs=4, sshUser="nixbuilder".
  mkBuilder =
    {
      maxJobs,
      sshUser,
      sshPublicKey,
      storePublicKey,
      supportedFeatures ? [ "big-parallel" ],
      speedFactor ? 10,
      publicHostKey ? null,
    }:
    {
      enable = true;
      inherit
        maxJobs
        speedFactor
        sshUser
        supportedFeatures
        sshPublicKey
        storePublicKey
        publicHostKey
        ;
    };

  # Content features come from the registry (modules/content-features.nix) so the
  # taxonomy lives in exactly one place — same list helpers.nix projects onto the
  # home seam. music/gaming are per-machine opt-ins; every graphical workstation
  # carries the rest, so `sharedContent` is spliced into each workstation below.
  contentFeatures = import ./content-features.nix;
  optInContent = [
    "music"
    "gaming"
  ];
  sharedContent = builtins.filter (f: !(builtins.elem f optInContent)) contentFeatures;
in
{
  # Structural features (read before config / outside home scope) listed here;
  # content features come from the registry. Framework-intrinsic structural
  # features (managed, mac, linux, nixos, interactive, laptop) are declared by
  # the nebula module itself (modules/nebula/default.nix `defaultFeatures`).
  nebula.features = [
    "work" # generic work feature
    "firefly" # specifically for firefly engineering
    "arbora" # specifically for arbora partners
    "azentic" # specifically for azentic
    "devbox" # for VM-based devboxes (any hypervisor)
    "tart" # for Tart hypervisor (macOS hosts)
    "kvm" # for KVM hypervisor (NixOS hosts)
    "determinate" # for Determinate Nix
    "tailscale" # for Tailscale VPN
    "llm" # for local LLM inference (provider chosen per-platform)
    "voice" # SuperWhisper voice integration for Claude Code (Mac-only)
    "omniwm" # OmniWM instead of AeroSpace at login (Mac-only)
    "nehalem" # CPU is pre-Haswell x86_64 (lacks AVX2)
    "nix-checkout" # this repo is checked out at ~/.config/nix (live-editable agent context)
  ]
  ++ contentFeatures;

  nebula.sharedDomain = "van-scylla.ts.net";

  nebula.hosts =
    let
      cloudshellCmd = proj: "/usr/bin/env DEVSHELL_PROJECT_ID=${proj} bash -l";

      # Portable U2F keys used across multiple machines
      portableU2fKeys = [
        "tuvcXGI/wWRVabcV+UUWX020RzbDI7HulNsYLY3Tl9CC1/wGPqwfF5r+SaDftEbfxm8DMl6eZrn3ePnJ0XOOfA==,Qy70KNjI9hqsn1vjMaX05+mnB593q1Bek2bf6KfiTbyGrnh/Lq4qXgRh8fBDJThsFkUlUSHwpg+B8GpbeOc9Wg==,es256,+presence"
        "sKyQL1tKpsjH1WsM+fZXysX4Cdff/N6FjS4G3SinILb5TZOF6JrFI4hdIYzmn+2kYXJru+DMHtSj/NRYrhDldA==,kP7KSC4S4Fqgei6HBZ/BFpS/Chun+4Kn6H0fZ2OyFEvq6y9jkqz+IWTrlk3XiU4DoBcdF/uj+Muofq/DTaQCMw==,es256,+presence"
        "KJW8IpdkSbj1mbCLbCpOIwpDXG7bp6xwx0BYs9nhz9jfKkQko8RqkcFT8pC6P6Z0pVsBpWGcjFuhC72cFcFENg==,XcXOiEvMm0z1urKGK6tNXaY3bHVvqK9d0RW2QoAHfIKxCuCA4PSbsLaq50LK83MhNWy2mzILS1QXDuWnHQhxWg==,es256,+presence"
      ];
    in
    rec {
      spectre = {
        name = "spectre.local";
        alias = "spectre";
        system = "aarch64-darwin";
        remotes = [
          csp
          spectre-devbox
          shirka
        ];
        features = [
          "determinate"
          "managed"
          "nix-checkout"
          "mac"
          "music"
          "firefly"
          "gaming"
          "tailscale"
          "voice"
        ]
        ++ sharedContent;
        u2fKeys = portableU2fKeys ++ [
          # desktop titan
          "7fZp73vnETk6Nen9OqNu49XEnQvlpqIIYYeNJDM4p/w1DprKpyqw8kvRCalbqMNwfLaElmbhHYKN4nKvMvoTPg==,yxC16UIBA7Ajkr/2uVVGx5DUCPLJOEYXHi8bs0KrTlFSL4SH+eF9rChm6V13jcldqSfL/d66REtrbRYqg5/0xQ==,es256,+presence"
        ];
        builder = mkBuilder {
          maxJobs = 8;
          sshUser = "yann";
          sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICOFQODLDegQzo1pEDrnzP6GJwmSudZ270EeXzsSr2d3 spectre-builder";
          storePublicKey = "spectre-builder:jBwyDL6nsUSwyNgy6iNYCZD0pDiXfqD0xvy3Avxib20=";
        };
      };

      ash = {
        name = "ash.local";
        alias = "ash";
        system = "aarch64-darwin";
        remotes = [
          csp
          ash-devbox
          shirka
        ];
        features = [
          "managed"
          "nix-checkout"
          "laptop"
          "mac"
          "work"
          "music"
          "firefly"
          "arbora"
          "azentic"
          "determinate"
          "gaming"
          "llm"
          "tailscale"
          "voice"
          "omniwm"
        ]
        ++ sharedContent;
        u2fKeys = portableU2fKeys ++ [
          # home dock yubikey
          "QKdeeNCt3nfvAUwc2bx4A/Lamg+dtCdU5Mdsq+L+GxBkbr0eO6oWsVwE7NmzMMVhbljYDs3CDwh34zWem9pqwQ==,NYMKNF72hkXSTZCWU4sQXdy0oGbmT6B0WSuuEabso5YzRM//ZU5EEOr9TJBP64tc6mliCAIBFBdoQPi6Mcdw0g==,es256,+presence"
          # laptop low-profile key
          "mEJg6bvtXfOO8r3USlUbN6xaW87kBR7xAlVTfeFxdQSAh06vNXqOLgbjQu4XHbM1qdmEQNlfhrErxfR6Jv5M8A==,iiS2fAX/OMD79/nSPRtG/OPVn326dvU/qV2EkxAfVvasuE2I98odrFgGA3IRJyBF8ucC+sEMt/uVekIs01uqhA==,es256,+presence"
        ];
        signingKey = "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBG2hEwJRPPMOebyTL7amVMsTnk/Iv9FKVk21dwmbaGvJWKc5qJhiSrvgOjgHFZJUGaBjbDsuXGhVCIHYZZo6Wus=";
        userSshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOk2ssX0+PedgzjBV87OZtHIKl6G4EVaSkbLZ7GDkHH1 yann@ash.local";
        builder = mkBuilder {
          maxJobs = 8;
          sshUser = "yann";
          sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJXjN5tmhFNXn0VC06tPgWLRYOEMqrNnS38fjHe+ClOc ash-builder";
          storePublicKey = "ash-builder:dzF0FVd4nvgsJE5NUybyngj9UXyF8FS+zjdsPPpPatM=";
        };
      };

      shirka = {
        name = "192.168.1.157";
        alias = "shirka";
        system = "x86_64-linux";
        remotes = [
          csp
          ash-devbox
          spectre-devbox
        ];
        features = [
          "managed"
          "nix-checkout"
          "nixos"
          "interactive"
          "work"
          "firefly"
          "arbora"
          "tailscale"
          "nehalem" # Ivy Bridge CPU (Xeon E5 v2) lacks AVX2
        ]
        ++ sharedContent;
        enableSwap = false;
        bootLabel = "boot";
        # Signs from the on-disk key rather than an agent: shirka runs headless
        # work (devshells, build agents) that never inherits an SSH_AUTH_SOCK.
        signingKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILbZS09DanZ4ArNLX+MXF2vh468WWkpPWz4EDkkIWFoJ yann@shirka";
        signingKeyFile = "~/.ssh/id_ed25519";
        builder = mkBuilder {
          maxJobs = 4;
          sshUser = "nixbuilder";
          supportedFeatures = [
            "nixos-test"
            "big-parallel"
            "kvm"
          ];
          sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIA6RaKDYN9eLKKmk2M7y+m5HBQ3WI0h8Y/FgNR9i9P7v shirka-builder";
          storePublicKey = "shirka-builder:ljFu1tbLM+lH2DNlKfGRZJyrdrWNnTlbKC82qQFJB8g=";
          # base64 of shirka's ssh-ed25519 host key, so the root-run daemon on
          # client hosts can verify it without a known_hosts entry.
          publicHostKey = "c3NoLWVkMjU1MTkgQUFBQUMzTnphQzFsWkRJMU5URTVBQUFBSUZlY0RQQzVhNFg4U1pkWGtIeEFSM2JsNXNTRFQ2OGhrcFlRWWc1bC8rZC8=";
        };
      };

      ash-devbox = {
        name = "192.168.1.82";
        alias = "ash-devbox";
        system = "aarch64-linux";
        remotes = [
          shirka
        ];
        features = [
          "managed"
          "nixos"
          "work"
          "tailscale"
        ];
        devbox = {
          hypervisor = "tart";
          guest = "linux";
          parentHost = "ash";
          nested = true; # ash is M5, supports nested virt via Virtualization.framework
          memoryMB = 32768;
          diskGB = 150;
        };
        sshOpts = {
          ForwardAgent = true;
          AddKeysToAgent = "yes";
        };
        bootLabel = "boot";
        enableSwap = false; # devbox-installer only creates ESP + nixos partitions
        builder = mkBuilder {
          maxJobs = 4;
          sshUser = "nixbuilder";
          supportedFeatures = [
            "nixos-test"
            "big-parallel"
          ];
          sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBu5UCinocrjwfRvjBhrjB7pQJFqdCNDpd6IC0NMkiq7 ash-devbox-builder";
          storePublicKey = "ash-devbox-builder:I0IgbNp3CBOF/4shE3EePUpcvokEQguuTyTbYfo3Bjc=";
        };
      };

      spectre-devbox = {
        name = "192.168.1.73";
        alias = "spectre-devbox";
        system = "aarch64-linux";
        remotes = [
          shirka
        ];
        features = [
          "managed"
          "nixos"
          "work"
          "tailscale"
        ];
        devbox = {
          hypervisor = "tart";
          guest = "linux";
          parentHost = "spectre";
        };
        sshOpts = {
          ForwardAgent = true;
          AddKeysToAgent = "yes";
        };
        bootLabel = "boot";
        enableSwap = false;
        builder = mkBuilder {
          maxJobs = 4;
          sshUser = "nixbuilder";
          supportedFeatures = [
            "nixos-test"
            "big-parallel"
          ];
          sshPublicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBUh7zw1mlXTTeT9S3EMTrMEdQ1LMUYgDEqhaurbfaYP spectre-devbox-builder";
          storePublicKey = "spectre-devbox-builder:AcPGiyR/CKrwZ+/f7IvbDqKARmyNRf10XqgmtWrGNMQ=";
        };
      };

      csp = {
        alias = "csp";
        user = "yann_hodique";
        system = "x86_64-linux";
        sshOpts = {
          IdentitiesOnly = true;
          IdentityFile = "~/.ssh/google_compute_engine";
          ProxyCommand = "~/.ssh/cloudshell_proxy perso";
          RemoteCommand = cloudshellCmd "personal-projects-179500";
          RequestTTY = "yes";
          StrictHostKeyChecking = "no";
          UserKnownHostsFile = "/dev/null";
        };
      };
    };
}
