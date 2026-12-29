# The nixsapOS profile: distro-specific settings. Exported as `nixosModules.default`.
{ config, lib, ... }:

{
  imports = [
    ./features/gaming.nix
    ./features/graphics-foss.nix
    ./features/homebrew.nix
    ./features/installer.nix
    ./features/plasma.nix
    ./features/portable-hardware.nix
    ./features/productivity.nix
    ./features/snap.nix
    ./system/base.nix
    ./system/desktop.nix
    ./system/linux.nix
    ./system/networking.nix
    ./system/users.nix
  ];

  # Defaults are set so that /etc/nixos/configuration.nix can change them.
  system.nixos =
    let
      secure = config.nixsapos.image.encryption.enable or false;
      performance = (config.nixsapos.gaming.selection or "minimal") == "unfree"
        && (config.nixsapos.productivity.selection or "minimal") == "unfree";
    in
    {
      variantName = lib.mkDefault (if secure then "Secure" else if performance then "Performance" else "Minimal");
      variant_id = lib.mkDefault (if secure then "secure" else if performance then "performance" else "minimal");
    };
  nixsapos.gaming = {
    enable = lib.mkDefault true;
    # "minimal" (default), "free" or "unfree".
    selection = lib.mkDefault "minimal";
  };
  nixsapos.graphicsFoss.enable = lib.mkDefault true;
  nixsapos.homebrew.enable = lib.mkDefault true;
  nixsapos.installer.enable = lib.mkDefault true;
  nixsapos.plasma = {
    enable = lib.mkDefault true;
    passwordlessLogin = lib.mkDefault (!(config.nixsapos.image.encryption.enable or false));
  };
  nixsapos.portableHardware = {
    enable = lib.mkDefault true;
    # Keep broadcom_sta (wl) in the image store for offline first-time setup on Macs; not loaded by default.
    broadcomWifi.precache = lib.mkDefault true;
  };
  nixsapos.productivity = {
    enable = lib.mkDefault true;
    # "minimal" (default), "free" or "unfree".
    selection = lib.mkDefault "minimal";
  };
  nixsapos.snap.enable = lib.mkDefault true;

  # git is required for some NixOS operations.
  programs.git.enable = true;
  # vim is provided as an alternative to the default nano text editor.
  programs.vim.enable = true;
}
