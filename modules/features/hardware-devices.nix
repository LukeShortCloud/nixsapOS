{ config, lib, pkgs, ... }:

let
  cfg = config.nixsapos.portableHardware;
  # Safe on every PC: matches Framework Laptop 16 by DMI at runtime.
  frameworkQuirks = ''
    [Framework Laptop 16 Keyboard Module]
    MatchName=Framework Laptop 16 Keyboard Module*
    MatchDMIModalias=dmi:*svnFramework:pnLaptop16*
    AttrKeyboardIntegration=internal
  '';
  # Safe on every PC: exits immediately unless running on an MSI Claw.
  msiClawSleepHook = pkgs.writeShellScript "msi-claw-wifi-sleep" ''
    vendor="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || true)"
    product="$(cat /sys/class/dmi/id/product_name 2>/dev/null || true)"
    case "$vendor:$product" in
      "Micro-Star International"*:Claw*)
        case "''${1:-}" in
          pre)
            ${pkgs.kmod}/bin/modprobe -r iwlmvm iwlwifi 2>/dev/null || true
            ;;
          post)
            ${pkgs.kmod}/bin/modprobe iwlwifi iwlmvm 2>/dev/null || true
            ;;
        esac
        ;;
    esac
  '';
  # Build broadcom_sta in an isolated nixpkgs evaluation so images can cache wl offline without loading it.
  broadcomStaPrecache =
    let
      isolatedPkgs = import pkgs.path {
        inherit (pkgs.stdenv.hostPlatform) system;
        config = {
          allowUnfreePredicate = pkg: (pkg.pname or "") == "broadcom-sta";
          allowInsecurePredicate = pkg: (pkg.pname or "") == "broadcom-sta";
        };
      };
    in
    isolatedPkgs.linuxPackages_latest.broadcom_sta;
in
{
  options.nixsapos.portableHardware = {
    framework.enable =
      lib.mkEnableOption "Framework quirks (hid_sensor_hub, capsule, NVMe) and framework-dsp";
    intelMac.enable =
      lib.mkEnableOption "Apple Intel Mac audio quirk (snd_hda_intel model=intel-mac-auto)";
    steamDeck.enable =
      lib.mkEnableOption "Valve Steam Deck S3 deep sleep and Jovian-NixOS firmware overrides";
    asus.enable = lib.mkEnableOption "ASUS laptop and ROG Ally daemon (asusd)";
    surface.enable =
      lib.mkEnableOption "Microsoft Surface kernel cache, iptsd touch daemon, and libwacom-surface";
    broadcomWifi = {
      enable = lib.mkEnableOption ''
        proprietary Broadcom Wi-Fi driver (broadcom_sta). Unfree, marked insecure in nixpkgs
        (requires nixpkgs.config.permittedInsecurePackages), and blacklists open-source drivers
      '';
      precache = lib.mkEnableOption
        "pre-cache broadcom_sta (wl) in /nix/store for offline activation without loading it";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      # Safe everywhere: IIO sensors activate only when present; DMI quirks only match target devices.
      hardware.sensor.iio.enable = true;
      environment.etc."libinput/local-overrides.quirks".text = frameworkQuirks;
      environment.systemPackages = [
        pkgs.asusctl
        pkgs.framework-tool
        pkgs.inputmodule-control
      ];
      environment.etc."systemd/system-sleep/msi-claw-wifi-sleep".source = msiClawSleepHook;
    }
    (lib.mkIf cfg.framework.enable {
      boot.blacklistedKernelModules = [ "hid_sensor_hub" ];
      boot.kernelParams = [ "nvme.noacpi=1" ];
      services.fwupd.uefiCapsuleSettings.DisableCapsuleUpdateOnDisk = true;
      environment.systemPackages = [
        pkgs.easyeffects
        (pkgs.callPackage ../../pkgs/framework-dsp.nix { })
      ];
      environment.pathsToLink = [ "/share/easyeffects" ];
    })
    (lib.mkIf cfg.intelMac.enable {
      boot.extraModprobeConfig = ''
        options snd_hda_intel model=intel-mac-auto
      '';
    })
    (lib.mkIf (cfg.broadcomWifi.precache && !cfg.surface.enable) {
      system.extraDependencies = [ broadcomStaPrecache ];
    })
    (lib.mkIf cfg.steamDeck.enable {
      boot.kernelParams = [ "mem_sleep_default=deep" ];
      hardware.firmware = lib.optionals (pkgs ? jovianPackages) [
        (lib.hiPrio pkgs.jovianPackages.linux-firmware-holo)
      ];
    })
    (lib.mkIf cfg.asus.enable {
      services.asusd.enable = true;
    })
    (lib.mkIf cfg.surface.enable {
      hardware.surface-kernel-cache.enable = true;
      # nixos-surface-kernel-cache pins nixpkgs 26.05, lacking kernel.buildDTBs and kernel.target used in 26.11.
      hardware.deviceTree.enable = lib.mkDefault false;
      system.boot.loader.kernelFile = lib.mkDefault "bzImage";
      services.iptsd.enable = true;
      services.udev.packages = [ pkgs.libwacom-surface ];
    })
    (lib.mkIf cfg.broadcomWifi.enable {
      boot.extraModulePackages = [ config.boot.kernelPackages.broadcom_sta ];
      boot.kernelModules = [ "wl" ];
      boot.blacklistedKernelModules = [
        "b43"
        "b43legacy"
        "bcm43xx"
        "bcma"
        "brcm80211"
        "brcmsmac"
        "brcmfmac"
        "brcmutil"
        "ndiswrapper"
        "ssb"
        "tg3"
      ];
      nixpkgs.config.allowUnfreePackages = [ "broadcom-sta" ];
    })
  ]);
}
