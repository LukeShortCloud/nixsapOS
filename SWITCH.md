# Switching to Another NixOS Distribution

Because nixsapOS separates the portable drive setup from the distribution itself, you can switch a nixsapOS drive to
another NixOS-based distribution—like [Kazeta](https://github.com/ShadowApex/kazeta-nix), a game console OS—and switch
back whenever you want, keeping your user account and drive layout intact.

**TABLE OF CONTENTS**

* [Switching to Another NixOS Distribution](#switching-to-another-nixos-distribution)
   * [How Switching Works](#how-switching-works)
   * [Example: nixsapOS + Kazeta](#example-nixsapos--kazeta)
      * [Notes About Kazeta](#notes-about-kazeta)
   * [Switching Forward and Back](#switching-forward-and-back)
   * [Other NixOS Distributions](#other-nixos-distributions)

## How Switching Works

Every entry in `/etc/nixos/flake.nix` combines three pieces:

| Piece | What It Owns | When Switching |
| --- | --- | --- |
| `/etc/nixos/configuration.nix` | User (`nixsap`), hostname, locale, `stateVersion`, and `encryption.enable` | Kept |
| `nixsapos.nixosModules.image` | Partitions, mounts, `systemd-boot`, first boot, encryption, USB tuning, flakes | Kept |
| Distribution module | Desktop or console UI, apps, kernel, networking, and branding | Replaced |

> Always pass the configuration name (`#nixsapos` or `#kazeta`) to `nixos-rebuild`, because the shared hostname cannot
> pick between multiple `nixosConfigurations` entries.

`nixsapos.nixosModules.image` includes an assertion that stops a build if no normal user is in `wheel`, so a switch
cannot accidentally lock you out of `sudo`.

## Example: nixsapOS + Kazeta

[kazeta-nix](https://github.com/ShadowApex/kazeta-nix) turns a system into a game console that autologins a `gamer`
user directly into Gamescope and mounts game carts from removable media. Adding it as a second output in
`/etc/nixos/flake.nix` lets one USB drive switch between a KDE Plasma desktop (`#nixsapos`) and a console (`#kazeta`).

Update `/etc/nixos/flake.nix`:

```nix
{
  description = "My nixsapOS system";

  inputs = {
    nixsapos.url = "github:LukeShortCloud/nixsapOS";
    kazeta.url = "github:ShadowApex/kazeta-nix";
  };

  # Optional: declare extra binary caches here (or in nix.settings) instead of only on the
  # command line, so later rebuilds keep using them.
  # nixConfig = {
  #   extra-substituters = [ "https://example.cachix.org" ];
  #   extra-trusted-public-keys = [ "example.cachix.org-1:..." ];
  # };

  outputs = { nixsapos, kazeta, ... }: {
    # Rebuild with `sudo nixos-rebuild switch --flake /etc/nixos#nixsapos`.
    nixosConfigurations.nixsapos = nixsapos.inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        nixsapos.nixosModules.default
        nixsapos.nixosModules.image
        ./configuration.nix
      ];
    };

    # Switch to Kazeta with `sudo nixos-rebuild switch --flake /etc/nixos#kazeta`.
    nixosConfigurations.kazeta = kazeta.inputs.nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = {
        kazeta = kazeta.outputs;
        kazetaPkgs = kazeta.outputs.packages.x86_64-linux;
      };
      modules = [
        kazeta.nixosModules.default
        nixsapos.nixosModules.image
        ./configuration.nix
        ({ lib, ... }: {
          # nixsapos.nixosModules.image already enables programs.nh.clean with the 5-generation
          # limit to protect the 512 MiB ESP.
          nix.gc.automatic = lib.mkForce false;

          # Secure image only: modules/image/secure.nix sets wheelNeedsPassword = true while
          # kazeta.nix sets false. Pick the policy you want (remove if on the minimal image).
          # security.sudo.wheelNeedsPassword = lib.mkForce true;
        })
      ];
    };
  };
}
```

### Notes About Kazeta

- **Own `nixpkgs`:** Using `kazeta.inputs.nixpkgs.lib.nixosSystem` lets Kazeta evaluate against its own `nixpkgs`
  (`nixos-unstable`) while `#nixsapos` stays on nixsapOS's stable `nixos-26.11`.
- **Users:** Kazeta adds its own passwordless `gamer` account (with `greetd` autologin into Gamescope). Your `nixsap`
  user stays intact because it lives in `./configuration.nix`.
- **Unfree packages:** `kazeta.nixosModules.default` sets `nixpkgs.config.allowUnfree = true`.
- **Binary caches:** Put any third-party substituters in `nixConfig` (shown above) or `nix.settings`, not only as CLI
  flags to `nixos-rebuild`, so they persist across rebuilds.

## Switching Forward and Back

1. Lock the new input in `/etc/nixos`:
   ```
   sudo nix flake lock /etc/nixos
   ```
   *(To pull newer versions later, run `sudo nix flake update --flake /etc/nixos`.)*
2. Switch to Kazeta (a reboot is recommended after switching display managers):
   ```
   sudo nixos-rebuild switch --flake /etc/nixos#kazeta
   ```
3. Switch back to nixsapOS:
   ```
   sudo nixos-rebuild switch --flake /etc/nixos#nixsapos
   ```

To undo the last switch immediately:

```
sudo nixos-rebuild switch --rollback
```

If a new generation fails to boot or load a session, pick an older generation from the `systemd-boot` menu at startup.

## Other NixOS Distributions

The same pattern works for any flake that exports a NixOS module:

1. Add the distribution's flake URL under `inputs` in `/etc/nixos/flake.nix`.
2. Add a `nixosConfigurations.<name>` entry importing that distribution's module, `nixsapos.nixosModules.image`, and
   `./configuration.nix`.
3. Never remove `nixsapos.image.encryption.enable` from `./configuration.nix` or change its value, or the drive will
   not boot.
