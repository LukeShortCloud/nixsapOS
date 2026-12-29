# nixsapOS

nixsapOS is a portable [NixOS](https://nixos.org/) distribution that runs directly from USB drives and SD cards. It is an experimental port of [winesapOS](https://github.com/winesapOS/winesapOS) to NixOS.

**TABLE OF CONTENTS**

* [nixsapOS](#nixsapos)
   * [Building](#building)
   * [Installing and Dual-Booting](#installing-and-dual-booting)
   * [Switching Distributions](#switching-distributions)
   * [Comparison with winesapOS](#comparison-with-winesapos)
   * [Missing Features](#missing-features)
   * [Not Planned by Design](#not-planned-by-design)


## Building

nixsapOS is built in a privileged container with Podman (recommended) or Docker. With [Task](https://taskfile.dev/) installed, build the images from the repository root:

```
$ go-task build:minimal
```
```
$ go-task build:secure
```

The images are written to `~/.cache/nixsapos/nixsapos.img` and `~/.cache/nixsapos/nixsapos-secure.img`. Boot one in a virtual machine with `go-task vm:minimal` or `go-task vm:secure`. Run `go-task` to list every task.

[CONTRIBUTING.md](CONTRIBUTING.md#building-the-image) has the manual Podman and Docker commands and explains the build.


## Installing and Dual-Booting

nixsapOS runs directly from USB/SD by default. It also includes an **optional** **Calamares** installer
(**Install nixsapOS (Optional)** desktop shortcut — never auto-launched) for installing to an internal drive or
dual-booting alongside Windows, SteamOS, Linux, or macOS (Intel Mac). See [DUALBOOT.md](DUALBOOT.md).


## Switching Distributions

Because the drive setup lives in `nixsapos.nixosModules.image`, you can switch a nixsapOS drive to another NixOS-based
distribution—such as [Kazeta](https://github.com/ShadowApex/kazeta-nix)—and switch back. See [SWITCH.md](SWITCH.md).


## Comparison with winesapOS

The nixsapOS column describes the planned proof-of-concept. It is updated as features land.

| Features | winesapOS 4 | nixsapOS |
| --- | --- | --- |
| Base distribution | Arch Linux or Manjaro | NixOS |
| Boot compatibility | UEFI and legacy BIOS | UEFI |
| Bootloader | GRUB (default) or systemd-boot | systemd-boot |
| Graphics drivers | AMD, Intel, NVIDIA, Parallels, QEMU/KVM (VirtIO-GPU Venus), VirtualBox, and VMware | AMD, Intel, NVIDIA (NVK and Nouveau only), and QEMU/KVM |
| Audio server | PipeWire | PipeWire |
| Read-only file system | No | No |
| Root file system | Btrfs | Btrfs |
| Logs | In RAM (persistent on the secure image) | In RAM (persistent on the secure image) |
| Root file system resize | During the first-time setup | Automatic on first boot |
| Encrypted file system | Yes (secure image) | Yes (secure image) |
| Firewall | firewalld (secure image) | firewalld (secure image) |
| Power management | TLP | TLP |
| System rollbacks | Btrfs snapshots (Snapper) | NixOS generations |
| Backups of `/home/` | Btrfs snapshots (Snapper) | Btrfs snapshots (Snapper) |
| Package managers (CLI) | flatpak, homebrew, nix, pacman, paru and yay (AUR), and snap | flatpak, homebrew, nix, and snap |
| Preferred package manager (CLI) | flatpak | nix |
| Package managers (GUI) | Discover (flatpak) and Shelly (AppImage, flatpak, pacman, and AUR) | Discover (flatpak) |
| Update type | Package manager | Declarative (`nixos-rebuild`) |
| Number of installed packages | Small (minimal image) or Large (performance and secure images) | Small |
| Productivity applications | Small (minimal image) or Large (performance and secure images) | Small (`minimal`) or Large (`free` or `unfree`) |
| Gaming applications | Small (minimal image) or Large (performance and secure images) | Small (`minimal`) or Large (`free` or `unfree`) |
| Image types | Minimal, performance, and secure | Minimal, performance, and secure |
| Linux kernels | Linux LTS and Linux Nobara | Latest stable Linux |
| Additional hardware drivers (Apple Intel Mac, ASUS, AYANEO, Framework Computer, Microsoft Surface, and more) | Yes | Partial |
| Desktop environment | KDE Plasma 6 | KDE Plasma 6 |
| Desktop theme | Breeze | Breeze |
| Display manager | Plasma Login Manager | Plasma Login Manager |
| Printing | CUPS (USB, network, Bluetooth, and PDF) | CUPS (USB, network with discovery, Bluetooth, and PDF) |
| Wine | Proton and GE-Proton | Proton and GE-Proton (`unfree`) |
| Game controller support | Large | Large (`minimal`, `free`, and `unfree`) |
| exFAT cross-platform storage | Yes (16 GiB by default, optional) | Yes (16 GiB, mandatory) |
| Unique UUIDs per flashed drive | No | Partition UUIDs (regenerated on first boot) |
| First-time setup wizard | Yes | No |
| Build method | Container or virtual machine | Container |
| Pre-built release image | Yes (minimal and performance) | Yes (minimal and secure) |


## Missing Features

These are the major winesapOS features that nixsapOS does not have yet.

- **Boot**
    - Legacy BIOS support.
    - Ventoy support. Not planned because `vtoyboot` does not support NixOS (upstream issue
      [`ventoy/vtoyboot#88`](https://github.com/ventoy/vtoyboot/issues/88)) or merged `systemd`-initrd hooks
      ([PR `#125`](https://github.com/ventoy/vtoyboot/pull/125),
      [issue `#129`](https://github.com/ventoy/vtoyboot/issues/129)). Booting a persistent raw image would require a
      custom stage-1 `systemd` initrd `dmsetup` hook and changes to first-boot `systemd-repart` / `nos-drive`.
- **Storage**
    - Some additional file systems: APFS, GlusterFS, HFS+, ZFS, s3fs, and more. nixsapOS supports Bcachefs, Btrfs, CIFS/SMB, EROFS, exFAT, F2FS, FAT, FATX, JFS, NFSv4, NTFS, SSHFS, and XFS.
- **Gaming**
    - EmuDeck. nixsapOS has RetroArch and RetroDECK instead.
    - NonSteamLaunchers (Steam can already add other games), RemotePlayWhatever (broken upstream), and GameImage (it can be downloaded). They are not planned.
    - The Nexus Mods app. It was discontinued upstream.
- **Productivity**
    - balenaEtcher, Flatseal, and the ZeroTier GUI. They are not in nixpkgs.
- **Hardware**
    - Default tools (`asusctl`, `framework_tool`, `inputmodule-control`), IIO sensors, and DMI-matched quirks are
      included for Framework Laptop 16 and MSI Claw, with opt-in `nixsapos.portableHardware` options for ASUS/ROG Ally
      (`asusd`), Framework (`framework-dsp`), Microsoft Surface (prebuilt `linux-surface` kernel via
      `nixos-surface-kernel-cache`, `iptsd`, and `libwacom-surface`), Valve Steam Deck (`mem_sleep_default=deep` and
      Jovian-NixOS firmware), and proprietary Broadcom Wi-Fi (unfree, marked insecure). Still missing:
      `aw87559-firmware` (AYANEO).
    - Apple Intel Mac (including T2) support. Most older models work with the upstream kernel, and opt-in
      `nixsapos.portableHardware.intelMac.enable` sets `snd_hda_intel model=intel-mac-auto`. The proprietary Broadcom
      `wl` driver (`broadcom_sta`, marked insecure in nixpkgs) is pre-cached in the image store for offline opt-in via
      `nixsapos.portableHardware.broadcomWifi.enable` and is not loaded by default.
- **Desktop**
    - Additional desktop environments (Cinnamon, COSMIC, GNOME, i3, Plasma Mobile, and Sway) and Xorg. They are not planned because each one is a single NixOS option that users can enable in `/etc/nixos/configuration.nix`.
- **Setup and upgrades**
    - The first-time setup wizard.
    - The winesapOS Upgrade wizard.
- **Security (secure image)**
    - Forced password resets.
- **Distribution formats**
    - Published images. The minimal and secure images, container tarball (`nixsapos-container`), and WSL2 tarball builder (`nixsapos-wsl`) can be built, but none are released yet.
    - Root file system tarball for chroot (not planned; use `nixos-enter` from a booted drive instead).


## Not Planned by Design

These winesapOS features are intentionally not ported because NixOS replaces them or they fall outside nixsapOS's
scope:

- **Arch tooling:** `pacman`, AUR helpers (`yay`/`paru`), `mkinitcpio`, DKMS, mirror scripts, and Arch upgrade/convert
  scripts are replaced by Nix, declarative modules, and `nixos-rebuild`.
- **Boot & rollbacks:** GRUB, `grub-btrfs`, Legacy BIOS, PXE network boot, and Ventoy (`vtoyboot` lacks NixOS and
  merged `systemd`-initrd support). NixOS generations with `systemd-boot` replace system rollbacks; optional Snapper
  snapshots remain for `/home` only.
- **System features:** proprietary NVIDIA drivers (NVK/Nouveau only), swap file / hibernation (RAM-only `zram` is used
  instead), Zsh / Oh My Zsh (Bash stays default), Shelly GUI, SteamOS/Manjaro branding, `sudo` timeout tweaks, and
  `tmate` (removed in NixOS 26.11 due to `CVE-2018-19387`).
- **Additional desktops & formats:** Xorg and extra desktop environments (enable directly in
  `/etc/nixos/configuration.nix`), and rootfs chroot tarballs (use `nixos-enter` instead).
