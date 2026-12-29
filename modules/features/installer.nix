{ config, lib, pkgs, ... }:

let
  cfg = config.nixsapos.installer;
  normalUsers = lib.attrNames (lib.filterAttrs (_: user: user.isNormalUser) config.users.users);
  desktopUser = lib.findFirst (_: true) null normalUsers;
  desktopDir = lib.optionalString (desktopUser != null) "${config.users.users.${desktopUser}.home}/Desktop";
  prepareScript = pkgs.writeShellApplication {
    name = "nixsapos-install-prepare";
    runtimeInputs = [ pkgs.btrfs-progs pkgs.gawk pkgs.gnugrep pkgs.util-linux ];
    text = builtins.readFile ../../scripts/nixsapos-install-prepare.sh;
  };
  moduleDesc = ''
    ---
    type: "job"
    name: "nixsapos-install"
    interface: "python"
    script: "main.py"
  '';
  settingsConf = ''
    ---
    modules-search: [ local, /etc/calamares/modules ]

    instances:
    - module: shellprocess
      id: prepare
      config: shellprocess_prepare.conf
    - module: nixsapos-install
      weight: 50

    sequence:
    - show:
      - welcome
      - locale
      - keyboard
      - users
      - partition
      - summary
    - exec:
      - shellprocess@prepare
      - partition
      - mount
      - nixsapos-install
      - umount
    - show:
      - finished

    branding: default
    prompt-install: true
    dont-chroot: false
    oem-setup: false
    disable-cancel: false
    disable-cancel-during-exec: false
    hide-back-and-next-during-exec: false
    quit-at-end: false
  '';
  partitionConf = ''
    ---
    efi:
      mountPoint: "/boot"
      recommendedSize: 1024MiB
      minimumSize: 256MiB
      label: "NXS-EFI2"

    userSwapChoices:
      - none

    enableLuksAutomatedPartitioning: true
    preCheckEncryption: false
    luksGeneration: luks2

    drawNestedPartitions: false
    alwaysShowPartitionLabels: true

    defaultPartitionTableType: gpt
    requiredPartitionTableType:
      - gpt

    defaultFileSystemType: btrfs
    availableFileSystemTypes:
      - btrfs

    initialPartitioningChoice: alongside
    initialSwapChoice: none

    partitionLayout:
      - name: "nixsapos-root2"
        filesystem: "btrfs"
        mountPoint: "/"
        size: 100%
  '';
  mountConf = ''
    ---
    extraMounts:
      - device: proc
        fs: proc
        mountPoint: /proc
      - device: sys
        fs: sysfs
        mountPoint: /sys
      - device: /dev
        mountPoint: /dev
        options: [ bind ]
      - device: tmpfs
        fs: tmpfs
        mountPoint: /run
      - device: /run/udev
        mountPoint: /run/udev
        options: [ bind ]
      - device: efivarfs
        fs: efivarfs
        mountPoint: /sys/firmware/efi/efivars
        efi: true

    btrfsSubvolumes:
      - mountPoint: /
        subvolume: ""
      - mountPoint: /home
        subvolume: /home

    mountOptions:
      - filesystem: default
        options: [ defaults, noatime ]
      - filesystem: efi
        options: [ rw, relatime, "fmask=0077", "dmask=0077", "shortname=mixed" ]
      - filesystem: btrfs
        options: [ rw, noatime, "commit=300", "compress-force=zstd:2" ]
  '';
  shellprocessPrepareConf = ''
    ---
    dontChroot: true
    script:
      - command: "${prepareScript}/bin/nixsapos-install-prepare"
        timeout: 3600
  '';
  finishedConf = ''
    ---
    restartNowMode: never
  '';
  welcomeConf = ''
    ---
    showSupportUrl: false
    showKnownIssuesUrl: false
    showReleaseNotesUrl: false
  '';
  desktopItem = pkgs.makeDesktopItem {
    name = "nixsapos-installer";
    desktopName = "Install nixsapOS (Optional)";
    comment = "Optionally install nixsapOS to an internal drive (supports dual-boot)";
    exec = "pkexec calamares -c /etc/calamares";
    icon = "system-software-install";
    categories = [ "System" ];
  };
in
{
  options.nixsapos.installer.enable =
    lib.mkEnableOption "optional Calamares installer (desktop shortcut only, never auto-launched)";

  config = lib.mkIf cfg.enable {
    security.polkit.enablePkexecWrapper = true;
    programs.partition-manager.enable = true;

    environment.systemPackages = [
      pkgs.btrfs-progs
      pkgs.calamares-nixos
      pkgs.dosfstools
      pkgs.efibootmgr
      pkgs.os-prober
      pkgs.pciutils
      prepareScript
      desktopItem
    ];

    environment.etc = {
      "calamares/settings.conf".text = settingsConf;
      "calamares/modules/partition.conf".text = partitionConf;
      "calamares/modules/mount.conf".text = mountConf;
      "calamares/modules/shellprocess_prepare.conf".text = shellprocessPrepareConf;
      "calamares/modules/finished.conf".text = finishedConf;
      "calamares/modules/welcome.conf".text = welcomeConf;
      "calamares/modules/nixsapos-install/module.desc".text = moduleDesc;
      "calamares/modules/nixsapos-install/main.py".source = ./installer/nixsapos-install-main.py;
    };

    # Place an optional desktop shortcut (copy once so the user can delete it); never autostart.
    systemd.tmpfiles.rules = lib.optionals (desktopUser != null) [
      "d ${desktopDir} 0755 ${desktopUser} - -"
      ("C ${desktopDir}/nixsapos-installer.desktop 0755 ${desktopUser} - - "
        + "${desktopItem}/share/applications/nixsapos-installer.desktop")
    ];
  };
}
