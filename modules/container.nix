{ lib, modulesPath, ... }:

{
  imports = [
    "${modulesPath}/virtualisation/docker-image.nix"
    ./headless.nix
  ];

  system.nixos = {
    variantName = "Container";
    variant_id = "container";
  };

  # Containers get networking from Docker/Podman, use flakes instead of channels, and skip host OOM management.
  networking.networkmanager.enable = lib.mkForce false;
  nix.channel.enable = false;
  systemd.oomd.enable = lib.mkForce false;

  users.users.nixsap = {
    extraGroups = [ "wheel" ];
    initialPassword = "nixsap";
    isNormalUser = true;
  };
}
