{ pkgs, ... }:

{
  # Use the newest kernel for the best support of new hardware.
  boot.kernelPackages = pkgs.linuxPackages_latest;
  boot.kernelParams = [
    # Poll controllers, keyboards, and mice every 1 ms for lower input latency.
    "usbhid.jspoll=1"
    "usbhid.kbpoll=1"
    "usbhid.mousepoll=1"
  ];
  boot.kernel.sysctl = {
    # Increase the open files limit for system processes.
    "fs.file-max" = 524288;
    # Increase memory mapping limit.
    "vm.max_map_count" = 16777216;
    # zram tuning.
    # https://rootpages.lukeshort.cloud/storage/file_systems.html#zram
    "vm.page-cluster" = 1;
    "vm.swappiness" = 180;
    "vm.watermark_boost_factor" = 0;
    "vm.watermark_scale_factor" = 125;
  };
  # Increase the open files limit for user processes.
  systemd.user.settings.Manager.DefaultLimitNOFILE = 524288;
  zramSwap = {
    # Fast lz4 primary compression with zstd registered for recompression (CONFIG_ZRAM_MULTI_COMP=y).
    algorithm = "lz4 zstd";
    enable = true;
    memoryPercent = 200;
  };
  # Recompress pages lz4 could not shrink past 2:1. type=idle needs CONFIG_ZRAM_TRACK_ENTRY_ACTIME (off in stock NixOS).
  systemd.services.zram-recompress = {
    description = "Recompress poorly compressed zram pages";
    unitConfig.ConditionPathExists = "/sys/block/zram0/recompress";
    serviceConfig = {
      Type = "oneshot";
      Nice = 19;
      CPUSchedulingPolicy = "idle";
    };
    script = ''
      echo "threshold=2048" > /sys/block/zram0/recompress
    '';
  };
  systemd.timers.zram-recompress = {
    description = "Periodically recompress poorly compressed zram pages";
    wantedBy = [ "timers.target" ];
    timerConfig = {
      OnBootSec = "10min";
      OnUnitActiveSec = "10min";
    };
  };
}
