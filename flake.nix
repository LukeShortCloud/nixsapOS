{
  description = "nixsapOS: a portable NixOS distribution that runs from a USB drive";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    # Declarative Flatpaks (services.flatpak.packages). Pinned to a release.
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=v0.8.0";
    # Steam Deck packages that are not in nixpkgs, such as dmemcg-booster. Only its packages are used; its modules are all off by default.
    jovian = {
      url = "github:Jovian-Experiments/Jovian-NixOS";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Snap package manager support (services.snap).
    nix-snapd = {
      url = "github:nix-community/nix-snapd";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # WSL2 support (wsl.enable and tarballBuilder).
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Prebuilt Microsoft Surface kernel binary cache (opt-in via nixsapos.portableHardware.surface.enable).
    surface-kernel-cache.url = "github:Fourthstruck/nixos-surface-kernel-cache";
  };

  outputs = { self, nixpkgs, nix-flatpak, jovian, nix-snapd, nixos-wsl, surface-kernel-cache }: {
    # Reusable NixOS modules. Other flakes can import these.
    nixosModules = {
      # The gaming module installs Flatpaks declaratively and uses Jovian-NixOS packages, so both come with it.
      # NixOS loads the same module path only once, even when it is imported twice.
      default = {
        imports = [
          ./modules
          nix-flatpak.nixosModules.nix-flatpak
          jovian.nixosModules.default
          nix-snapd.nixosModules.default
          surface-kernel-cache.nixosModules.surface-kernel-cache
        ];
      };
      gaming = {
        imports = [ ./modules/features/gaming.nix nix-flatpak.nixosModules.nix-flatpak jovian.nixosModules.default ];
      };
      graphics-foss = ./modules/features/graphics-foss.nix;
      homebrew = ./modules/features/homebrew.nix;
      # The drive. It also keeps this nixsapOS source in every generation, so /etc/nixos can rebuild offline.
      image = {
        imports = [ ./modules/image ];
        nixsapos.image.flake = self;
      };
      plasma = ./modules/features/plasma.nix;
      portable-hardware = {
        imports = [
          ./modules/features/portable-hardware.nix
          surface-kernel-cache.nixosModules.surface-kernel-cache
        ];
      };
      productivity = ./modules/features/productivity.nix;
      snap = {
        imports = [ ./modules/features/snap.nix nix-snapd.nixosModules.default ];
      };
    };

    # A complete nixsapOS system built from the modules above.
    nixosConfigurations.nixsapos = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        self.nixosModules.default
        self.nixosModules.image
        # The same file that the image installs to /etc/nixos.
        ./templates/host/configuration.nix
      ];
    };
    # The secure image: the same system with an encrypted root partition.
    # The build writes `true` into its /etc/nixos/configuration.nix.
    nixosConfigurations.nixsapos-secure = self.nixosConfigurations.nixsapos.extendModules {
      modules = [ { nixsapos.image.encryption.enable = nixpkgs.lib.mkForce true; } ];
    };
    # The performance image: full free and unfree gaming and productivity applications.
    nixosConfigurations.nixsapos-performance = self.nixosConfigurations.nixsapos.extendModules {
      modules = [
        {
          nixsapos.image.name = "nixsapos-performance";
          nixsapos.gaming.selection = "unfree";
          nixsapos.productivity.selection = "unfree";
          system.nixos = {
            variantName = "Performance";
            variant_id = "performance";
          };
        }
      ];
    };
    # A headless systemd system container tarball for Docker and Podman.
    nixosConfigurations.nixsapos-container = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        self.nixosModules.default
        ./modules/container.nix
      ];
    };
    # A WSL2 distribution built with NixOS-WSL.
    nixosConfigurations.nixsapos-wsl = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        nixos-wsl.nixosModules.default
        self.nixosModules.default
        ./modules/wsl.nix
      ];
    };

    # The flake installed to /etc/nixos. Start a new one with `nix flake init -t github:LukeShortCloud/nixsapOS`.
    templates.default = {
      path = ./templates/host;
      description = "A nixsapOS system";
      welcomeText = "Add your own changes to configuration.nix. Apply them by running `sudo nixos-rebuild switch --flake .` in this directory.";
    };

    # Build the flashable raw disk image in $NIXSAPOS_OUTPUT_DIR as root, in a privileged container: `nix run .#nixsapos-build`.
    packages.x86_64-linux.fatx = nixpkgs.legacyPackages.x86_64-linux.callPackage ./pkgs/fatx.nix { };
    packages.x86_64-linux.framework-dsp =
      nixpkgs.legacyPackages.x86_64-linux.callPackage ./pkgs/framework-dsp.nix { };
    packages.x86_64-linux.nixsapos-build = self.nixosConfigurations.nixsapos.config.system.build.nixsaposBuild;
    # The secure image in $NIXSAPOS_OUTPUT_DIR/nixsapos-secure.img: `nix run .#nixsapos-build-secure`.
    packages.x86_64-linux.nixsapos-build-secure = self.nixosConfigurations.nixsapos-secure.config.system.build.nixsaposBuild;
    # The performance image in $NIXSAPOS_OUTPUT_DIR/nixsapos-performance.img.
    packages.x86_64-linux.nixsapos-build-performance =
      self.nixosConfigurations.nixsapos-performance.config.system.build.nixsaposBuild;
    # The system container tarball for Docker and Podman: `nix build .#nixsapos-container`.
    packages.x86_64-linux.nixsapos-container =
      self.nixosConfigurations.nixsapos-container.config.system.build.tarball.override {
        compressCommand = "zstd -T0 -3";
        compressionExtension = ".zst";
        extraInputs = [ nixpkgs.legacyPackages.x86_64-linux.zstd ];
      };
    # Builds the WSL2 tarball (nixos.wsl) when run as root: `nix run .#nixsapos-wsl`.
    packages.x86_64-linux.nixsapos-wsl = self.nixosConfigurations.nixsapos-wsl.config.system.build.tarballBuilder;

    # Each reusable module must work on any NixOS system.
    checks.x86_64-linux = import ./checks { inherit self nixpkgs; };
  };
}
