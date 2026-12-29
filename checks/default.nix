{ self, nixpkgs }:

let
  pkgs = nixpkgs.legacyPackages.x86_64-linux;

  # Flatpak needs XDG desktop portal (automatically provided by KDE Plasma).
  desktopPortal = {
    xdg.portal = {
      enable = true;
      extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
      config.common.default = "*";
    };
  };

  # Evaluate a minimal NixOS system that only uses the given modules (no nixsapOS profile).
  # The check passes if the system evaluates. Nothing is built.
  checkModules = name: modules:
    let
      system = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        modules = modules ++ [
          {
            boot.loader.grub.enable = false;
            fileSystems."/" = {
              device = "none";
              fsType = "tmpfs";
            };
            system.stateVersion = "26.05";
          }
        ];
      };
    in
    pkgs.writeText "check-${name}" (builtins.unsafeDiscardStringContext system.config.system.build.toplevel.drvPath);

  # The nixsapOS profile with the image module, for the minimal (false) or the secure (true) image. Nothing is built.
  imageSystem = secure: nixpkgs.lib.nixosSystem {
    system = "x86_64-linux";
    modules = [
      self.nixosModules.default
      self.nixosModules.image
      {
        nixsapos.image.encryption.enable = secure;
        system.stateVersion = "26.05";
      }
    ];
  };
in
{
  # Each level of applications.
  gaming-minimal = checkModules "gaming-minimal" [
    self.nixosModules.gaming
    { nixsapos.gaming.enable = true; }
  ];
  gaming-free = checkModules "gaming-free" [
    self.nixosModules.gaming
    { nixsapos.gaming = { enable = true; selection = "free"; }; }
  ];
  gaming-unfree = checkModules "gaming-unfree" [
    self.nixosModules.gaming
    desktopPortal
    { nixsapos.gaming = { enable = true; selection = "unfree"; }; }
  ];
  # Both features install proprietary packages and share one allow list.
  gaming-productivity-unfree = checkModules "gaming-productivity-unfree" [
    self.nixosModules.gaming
    self.nixosModules.productivity
    desktopPortal
    {
      nixsapos.gaming = { enable = true; selection = "unfree"; };
      nixsapos.productivity = { enable = true; selection = "unfree"; };
    }
  ];
  graphics-foss = checkModules "graphics-foss" [
    self.nixosModules.graphics-foss
    { nixsapos.graphicsFoss.enable = true; }
  ];
  homebrew = checkModules "homebrew" [
    self.nixosModules.homebrew
    { nixsapos.homebrew.enable = true; }
  ];
  installer = checkModules "installer" [
    self.nixosModules.installer
    { nixsapos.installer.enable = true; }
  ];
  plasma = checkModules "plasma" [
    self.nixosModules.plasma
    { nixsapos.plasma.enable = true; }
  ];
  portable-hardware = checkModules "portable-hardware" [
    self.nixosModules.portable-hardware
    { nixsapos.portableHardware.enable = true; }
  ];
  portable-hardware-devices = checkModules "portable-hardware-devices" [
    self.nixosModules.portable-hardware
    {
      nixsapos.portableHardware = {
        enable = true;
        asus.enable = true;
        framework.enable = true;
        intelMac.enable = true;
        steamDeck.enable = true;
        surface.enable = true;
      };
    }
  ];
  # Each level of applications.
  productivity-minimal = checkModules "productivity-minimal" [
    self.nixosModules.productivity
    { nixsapos.productivity.enable = true; }
  ];
  productivity-free = checkModules "productivity-free" [
    self.nixosModules.productivity
    { nixsapos.productivity = { enable = true; selection = "free"; }; }
  ];
  productivity-unfree = checkModules "productivity-unfree" [
    self.nixosModules.productivity
    { nixsapos.productivity = { enable = true; selection = "unfree"; }; }
  ];
  snap = checkModules "snap" [
    self.nixosModules.snap
    { nixsapos.snap.enable = true; }
  ];

  # A configuration.nix without an administrator fails the build, for example one from before users moved into it.
  image-no-administrator =
    let
      system = imageSystem false;
      failed = builtins.filter (assertion: !assertion.assertion) system.config.assertions;
    in
    assert nixpkgs.lib.any (assertion: nixpkgs.lib.hasPrefix "No normal user is an administrator" assertion.message) failed;
    pkgs.writeText "check-image-no-administrator" "";

  # Only the minimal image skips the password at the login screen.
  image-passwordless-login =
    let
      passwordless = secure: (imageSystem secure).config.security.pam.services.plasmalogin.rules.auth ? nopasswdlogin;
    in
    assert passwordless false;
    assert !(passwordless true);
    pkgs.writeText "check-image-passwordless-login" "";

  # Minimal and secure images expose matching os-release variant metadata.
  image-os-release-variant =
    let
      variant = secure: (imageSystem secure).config.system.nixos.variant_id;
    in
    assert variant false == "minimal";
    assert variant true == "secure";
    pkgs.writeText "check-image-os-release-variant" "";
}
# NixOS tests that start the system in a container and check it.
// (
  let
    containerTests = import ./containers.nix { inherit self nixpkgs; };
  in
  containerTests // {
    # All container tests in one check, for GitHub Actions. It has no KVM for the virtual machine tests.
    containers = pkgs.linkFarmFromDrvs "containers" (builtins.attrValues containerTests);
  }
)
# NixOS tests that start the system in a virtual machine for additional hardware support.
// import ./vms.nix { inherit self nixpkgs; }
