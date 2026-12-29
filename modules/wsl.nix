{ ... }:

{
  imports = [
    ./headless.nix
  ];

  system.nixos = {
    variantName = "WSL";
    variant_id = "wsl";
  };

  wsl = {
    enable = true;
    defaultUser = "nixsap";
  };

  # NixOS-WSL creates the defaultUser account; keep nixsapOS defaults on top of it.
  users.users.nixsap.initialPassword = "nixsap";
}
