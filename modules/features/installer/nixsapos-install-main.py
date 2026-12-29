#!/usr/bin/env python3
"""Calamares job module that generates a declarative nixsapOS config and runs nixos-install."""

import os
import re
import subprocess
from pathlib import Path

import libcalamares

EFI_LABELS = {
    "arch": "Arch Linux",
    "centos": "CentOS",
    "debian": "Debian",
    "endeavouros": "EndeavourOS",
    "fedora": "Fedora",
    "garuda": "Garuda Linux",
    "manjaro": "Manjaro",
    "microsoft": "Windows Boot Manager",
    "nobara": "Nobara",
    "opensuse": "openSUSE",
    "pop": "Pop!_OS",
    "pop_os": "Pop!_OS",
    "redhat": "Red Hat Enterprise Linux",
    "refind": "rEFInd Boot Manager",
    "steamos": "SteamOS",
    "ubuntu": "Ubuntu",
    "zorin": "Zorin OS",
}

EFI_CANDIDATES = (
    "shimx64.efi",
    "shim.efi",
    "Boot/bootmgfw.efi",
    "bootmgfw.efi",
    "steamcl.efi",
    "grubx64.efi",
    "grub.efi",
    "systemd-bootx64.efi",
    "refind_x64.efi",
    "bootx64.efi",
)


def read_dmi(name):
    path = Path("/sys/class/dmi/id") / name
    try:
        return path.read_text(encoding="utf-8").strip()
    except OSError:
        return ""


def detect_other_efi_entries(root_mount):
    """Find other UEFI loaders on the target ESP (systemd-boot auto-detects Windows on the same ESP)."""
    efi_dir = Path(root_mount) / "boot" / "EFI"
    if not efi_dir.is_dir():
        return {}

    entries = {}
    for vendor_dir in sorted(efi_dir.iterdir()):
        if not vendor_dir.is_dir():
            continue
        vendor = vendor_dir.name
        key = vendor.lower()
        if key in {"boot", "linux", "microsoft", "nixos", "systemd"}:
            continue
        for candidate in EFI_CANDIDATES:
            loader = vendor_dir / candidate
            if loader.is_file():
                title = EFI_LABELS.get(key, vendor)
                slug = re.sub(r"[^a-z0-9_-]", "-", key)
                entries[f"dualboot-{slug}.conf"] = (
                    f"title {title}\n"
                    f"efi /EFI/{vendor}/{candidate}\n"
                    f"sort-key z_{slug}\n"
                )
                break
    return entries


def detect_broadcom_wifi():
    try:
        out = subprocess.check_output(["lspci", "-n"], text=True, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.CalledProcessError):
        return False
    return bool(re.search(r"0280:\s*14e4:", out))


def nix_str(value):
    return '"' + str(value).replace("\\", "\\\\").replace('"', '\\"') + '"'


def is_luks_root(partitions):
    for part in partitions:
        if part.get("mountPoint") == "/" and part.get("luksMapperName"):
            return True
    return False


def format_extra_entries(entries):
    if not entries:
        return ""
    lines = ["  boot.loader.systemd-boot.extraEntries = {"]
    for name, content in entries.items():
        lines.append(f"    {nix_str(name)} = ''")
        for line in content.splitlines():
            lines.append(f"      {line}")
        lines.append("    '';")
    lines.append("  };")
    return "\n".join(lines) + "\n"


def run():
    gs = libcalamares.globalstorage
    root = gs.value("rootMountPoint")
    if not root:
        return ("Installation failed", "Calamares did not provide rootMountPoint.")

    username = gs.value("username") or "nixsap"
    hostname = gs.value("hostname") or "nixsapos"
    password = gs.value("password") or ""
    locale_conf = gs.value("localeConf") or {}
    locale = locale_conf.get("LANG", "en_US.UTF-8")
    region = gs.value("locationRegion") or ""
    zone = gs.value("locationZone") or ""
    timezone = f"{region}/{zone}" if region and zone else ""
    partitions = gs.value("partitions") or []
    encrypted = is_luks_root(partitions)

    etc_nixos = Path(root) / "etc" / "nixos"
    etc_nixos.mkdir(parents=True, exist_ok=True)

    libcalamares.job.setprogress(0.1)
    hw_cfg = subprocess.check_output(
        ["nixos-generate-config", "--root", root, "--show-hardware-config"],
        text=True,
    )
    (etc_nixos / "hardware-configuration.nix").write_text(hw_cfg, encoding="utf-8")

    vendor = read_dmi("sys_vendor")
    intel_mac = vendor.startswith("Apple")
    broadcom_present = detect_broadcom_wifi()
    extra_entries = detect_other_efi_entries(root)

    groups = ["networkmanager", "wheel"]
    if not encrypted:
        groups.insert(1, "nopasswdlogin")
    groups_nix = " ".join(nix_str(g) for g in groups)

    pw_line = f"initialPassword = {nix_str(password)};" if password else 'initialPassword = "nixsap";'
    tz_lines = (
        f"  services.automatic-timezoned.enable = false;\n  time.timeZone = {nix_str(timezone)};\n"
        if timezone
        else ""
    )
    security_lines = (
        "  system.nixos.variantName = \"Secure\";\n"
        "  system.nixos.variant_id = \"secure\";\n"
        "  nixsapos.plasma.passwordlessLogin = false;\n"
        "  security.sudo.wheelNeedsPassword = true;\n"
        "  services.firewalld.enable = true;\n"
        "  networking.nftables.enable = true;\n"
        "  security.apparmor.enable = true;\n"
        if encrypted
        else ""
    )
    mac_line = "  nixsapos.portableHardware.intelMac.enable = true;\n" if intel_mac else ""
    broadcom_note = (
        "  # Broadcom Wi-Fi detected (14e4). Enable only if open-source drivers fail (marked insecure in nixpkgs):\n"
        "  # nixsapos.portableHardware.broadcomWifi.enable = true;\n"
        if broadcom_present
        else ""
    )

    cfg = (
        "{ config, lib, pkgs, ... }:\n"
        "{\n"
        "  imports = [ ./hardware-configuration.nix ];\n\n"
        f"  i18n.defaultLocale = {nix_str(locale)};\n"
        f"  networking.hostName = {nix_str(hostname)};\n"
        f"{tz_lines}\n"
        f"  users.users.{username} = {{\n"
        f"    extraGroups = [ {groups_nix} ];\n"
        f"    {pw_line}\n"
        "    isNormalUser = true;\n"
        "  };\n\n"
        "  boot.loader.systemd-boot.enable = true;\n"
        "  boot.loader.systemd-boot.configurationLimit = 10;\n"
        "  boot.loader.efi.canTouchEfiVariables = true;\n"
        "  boot.tmp.useTmpfs = true;\n"
        f"{format_extra_entries(extra_entries)}\n"
        '  system.stateVersion = "26.05";\n'
        "  # Already installed; re-enable if you want the optional installer shortcut again.\n"
        "  nixsapos.installer.enable = false;\n"
        f"{security_lines}{mac_line}{broadcom_note}\n"
        "  services.openssh.enable = true;\n"
        "  systemd.services.sshd.wantedBy = lib.mkForce [ ];\n"
        "}\n"
    )
    (etc_nixos / "configuration.nix").write_text(cfg, encoding="utf-8")

    # Omit nixosModules.image on internal/dual-boot installs (avoids label mounts, repart, and nos-drive).
    flake_text = (
        "{\n"
        '  description = "My nixsapOS system";\n\n'
        '  inputs.nixsapos.url = "github:LukeShortCloud/nixsapOS";\n\n'
        "  outputs = { nixsapos, ... }: {\n"
        "    nixosConfigurations.nixsapos = nixsapos.inputs.nixpkgs.lib.nixosSystem {\n"
        '      system = "x86_64-linux";\n'
        "      modules = [\n"
        "        nixsapos.nixosModules.default\n"
        "        ./configuration.nix\n"
        "      ];\n"
        "    };\n"
        "  };\n"
        "}\n"
    )
    (etc_nixos / "flake.nix").write_text(flake_text, encoding="utf-8")

    if Path("/etc/nixos/flake.lock").is_file():
        (etc_nixos / "flake.lock").write_text(
            Path("/etc/nixos/flake.lock").read_text(encoding="utf-8"),
            encoding="utf-8",
        )

    libcalamares.job.setprogress(0.25)
    cmd = [
        "nixos-install",
        "--root",
        root,
        "--flake",
        f"path:{etc_nixos}#nixsapos",
        "--no-root-passwd",
        "--no-channel-copy",
        "--option",
        "build-dir",
        "/nix/var/nix/builds",
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True)
    if proc.returncode != 0:
        details = (proc.stdout + "\n" + proc.stderr)[-4000:]
        return ("nixos-install failed", details)

    libcalamares.job.setprogress(1.0)
    return None
