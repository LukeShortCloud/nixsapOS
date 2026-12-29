{ lib, ... }:

{
  # Shared headless settings for targets that share the host kernel (containers, WSL2).
  nixsapos.gaming.enable = false;
  nixsapos.graphicsFoss.enable = false;
  nixsapos.installer.enable = false;
  nixsapos.plasma.enable = false;
  nixsapos.portableHardware.enable = false;
  nixsapos.snap.enable = false;

  services.avahi.enable = lib.mkForce false;
  services.automatic-timezoned.enable = lib.mkForce false;
  services.fwupd.enable = lib.mkForce false;
  services.kmscon.enable = lib.mkForce false;
  services.printing.enable = lib.mkForce false;
  zramSwap.enable = lib.mkForce false;
  systemd.services.zram-recompress.enable = false;
  systemd.timers.zram-recompress.enable = false;

  i18n.defaultLocale = "en_US.UTF-8";
  networking.hostName = "nixsapos";
  time.timeZone = "UTC";
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  system.stateVersion = "26.05";
}
