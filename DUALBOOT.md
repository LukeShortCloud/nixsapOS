# Dual-Booting and Internal Drive Installation

nixsapOS is designed to run directly from a USB drive or SD card. It also includes an **optional** graphical
**Calamares** installer (**Install nixsapOS (Optional)** desktop shortcut and application menu entry) if you want
to install to an internal drive or dual-boot alongside another OS. The installer **never launches automatically**.

**TABLE OF CONTENTS**

* [Dual-Booting and Internal Drive Installation](#dual-booting-and-internal-drive-installation)
   * [How the Installer Works](#how-the-installer-works)
   * [Dual-Booting with Windows](#dual-booting-with-windows)
   * [Dual-Booting with SteamOS](#dual-booting-with-steamos)
   * [Dual-Booting on Older Intel Macs](#dual-booting-on-older-intel-macs)
   * [Manual `systemd-boot` Entries](#manual-systemd-boot-entries)


## How the Installer Works

1. **Pre-partition repair:** Before shrinking partitions, `nixsapos-install-prepare` clears stale Btrfs free-space
   trees on unmounted partitions (common on Fedora and SteamOS) so `btrfs check` does not abort Calamares.
2. **Partitioning:** Defaults to **GPT**, **Btrfs** (top-level `/` plus `/home` subvolume with `compress-force=zstd:2`,
   `noatime`, `commit=300`), **Install alongside**, optional **LUKS2** encryption, and an ESP at `/boot` (`NXS-EFI2`,
   `1024 MiB` recommended).
3. **Declarative NixOS config:** Generates `/etc/nixos/hardware-configuration.nix` (UUID-based so it never collides
   with the USB drive), `/etc/nixos/configuration.nix`, and `/etc/nixos/flake.nix` importing `nixosModules.default`
   only — **not** `nixosModules.image`, so `systemd-repart`, label mounts, and `nos-drive` are not used on internal
   drives.
4. **Bootloader:** Configures `systemd-boot` (`canTouchEfiVariables = true`, `configurationLimit = 10`) and adds
   `boot.loader.systemd-boot.extraEntries` for other Linux/EFI loaders found on the same ESP.
5. **Install:** Runs `nixos-install --option build-dir /nix/var/nix/builds`. Heavy packages reuse the USB drive's
   `/nix/store/`; keep an internet connection available in case small config derivations need build inputs.


## Dual-Booting with Windows

- **Before shrinking:** Disable **Fast Startup** in Windows, and suspend **BitLocker** (or save your recovery key)
  before resizing the Windows partition.
- **Same ESP vs. separate ESP:** `systemd-boot` automatically detects **Windows Boot Manager** when Windows and
  nixsapOS share the same ESP. If Windows is on a separate ESP/drive, add `boot.loader.systemd-boot.windows` to
  `/etc/nixos/configuration.nix` (see [Manual `systemd-boot` Entries](#manual-systemd-boot-entries)).
- **Clock drift:** Linux uses UTC for the hardware clock by default. In Windows, set
  `RealTimeIsUniversal` (`DWORD = 1`) under
  `HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation` to prevent clock drift between OSes.


## Dual-Booting with SteamOS

- Shrink the SteamOS home partition from a live USB (or Calamares **Install alongside**).
- `nixsapos-install-prepare` automatically clears stale Btrfs free-space trees if `btrfs check` flags them.
- The installer detects `/EFI/steamos/steamcl.efi` when sharing an ESP and adds a `SteamOS` entry to `systemd-boot`.
- Because internal installs use UUID mounts instead of `LABEL=nixsapos-root`, your USB drive and internal install can
  both be plugged in safely without colliding.


## Dual-Booting on Older Intel Macs

- **Shrink macOS first:** Use **Disk Utility** inside macOS to shrink the APFS container and leave free space (do not
  shrink APFS from Linux).
- **Boot picker:** Hold **Option (Alt)** at startup to choose between macOS (`EFI Boot` / APFS) and nixsapOS via
  Apple's Startup Manager. `systemd-boot` cannot directly boot APFS volumes on its own.
- **Audio:** The installer automatically detects `Apple` DMI vendor and enables
  `nixsapos.portableHardware.intelMac.enable = true;` (`options snd_hda_intel model=intel-mac-auto`).
- **Broadcom Wi-Fi (`wl`):** If your Mac has a Broadcom card (`14e4`), the installer adds a commented hint in
  `/etc/nixos/configuration.nix`. The `broadcom_sta` driver is pre-cached in the image store for offline activation
  via `nixsapos.portableHardware.broadcomWifi.enable = true;` — **note** nixpkgs marks it **insecure**
  (`CVE-2019-9501`, `CVE-2019-9502`), so you must also add it to `nixpkgs.config.permittedInsecurePackages` if you
  choose to enable it.


## Manual `systemd-boot` Entries

For Windows on a **separate** ESP/drive, find the EFI device handle in the UEFI shell (`map -r`) and add:

```nix
boot.loader.systemd-boot.windows = {
  "10".efiDeviceHandle = "HD0c3";
};
```

For another EFI loader on the **same** ESP:

```nix
boot.loader.systemd-boot.extraEntries = {
  "other-os.conf" = ''
    title Other OS
    efi /EFI/other/bootx64.efi
    sort-key z_other
  '';
};
```

Apply changes with `sudo nixos-rebuild switch --flake /etc/nixos#nixsapos`.
