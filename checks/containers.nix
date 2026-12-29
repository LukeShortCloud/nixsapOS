{ self, nixpkgs }:

let
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  pythonList = list: "[${pkgs.lib.concatMapStringsSep ", " (item: ''"${item}"'') list}]";

  testFlathub = import ./test-flathub.nix { inherit pkgs; };

  # Start a NixOS system with the given modules in a systemd-nspawn container and run the Python test script against it.
  # Every test also checks that no services failed, except for the ones in `container_failures`.
  containerTest = name: { modules, testScript }: pkgs.testers.runNixOSTest {
    inherit name;
    # The modules change nixpkgs: the Jovian-NixOS overlay and the allowed unfree packages.
    node.pkgsReadOnly = false;
    containers.machine = { lib, ... }: {
      imports = modules;
      # A normal user, like the one in /etc/nixos/configuration.nix.
      users.users.nixsap.isNormalUser = true;
      # CUPS refuses its own files because the Nix store is not owned by root in the test. It then retries every millisecond and floods the log.
      services.printing.enable = lib.mkForce false;
    };
    testScript = ''
      # These services fail in any container test and work on a real drive.
      container_failures = {
          # The Nix build sandbox does not allow setuid programs.
          "suid-sgid-wrappers.service",
          # The container cannot mount file systems.
          "var-lib-nfs-rpc_pipefs.mount",
          # The container has no network or Wi-Fi devices.
          "resolvconf.service",
          "wpa_supplicant.service",
      }


      def commands_exist(*commands):
          for command in commands:
              machine.succeed(f"test -x /run/current-system/sw/bin/{command}")


      def commands_missing(*commands):
          for command in commands:
              machine.fail(f"test -e /run/current-system/sw/bin/{command}")


      # Only checks that the services start at boot. Hardware daemons cannot run in a container.
      def services_enabled(*units):
          for unit in units:
              machine.succeed(f"systemctl is-enabled {unit}")


      machine.wait_for_unit("multi-user.target")

      ${testScript}

      with subtest("no failed services"):
          failed = set(machine.succeed("systemctl --failed --no-legend --plain | awk '{ print $1 }'").split())
          assert failed <= container_failures, f"failed services: {sorted(failed - container_failures)}"
    '';
  };

  # Commands from each level of the feature modules. Each level also has the commands of the levels before it.
  gamingFree = [ "heroic" "lutris" "retroarch" ];
  gamingUnfree = [ "Discord" "steam" ];
  productivityFree = [ "calibre" "gimp" "libreoffice" "vlc" ];
  productivityUnfree = [ "google-chrome-stable" "veracrypt" ];
in
{
  # The nixsapOS profile with the same /etc/nixos/configuration.nix as the image.
  container-profile-minimal = containerTest "container-profile-minimal" {
    modules = [
      self.nixosModules.default
      ../templates/host/configuration.nix
      # configuration.nix sets this option. It comes from nixosModules.image. The test cannot use it because it has its own drive and boot loader.
      ({ lib, ... }: { options.nixsapos.image.encryption.enable = lib.mkOption { type = lib.types.bool; }; })
    ];
    testScript = ''
      with subtest("the nixsap user is in its groups"):
          groups = machine.succeed("id --name --groups nixsap").split()
          for group in ["networkmanager", "nopasswdlogin", "wheel"]:
              assert group in groups, f"nixsap is not in {group}: {groups}"

      with subtest("sshd is installed but not started"):
          machine.succeed("systemctl cat sshd.service")
          machine.fail("systemctl is-active sshd.service")

      with subtest("sudo needs no password"):
          machine.succeed("grep -E '^%wheel.*NOPASSWD' /etc/sudoers")

      with subtest("KWallet is off"):
          machine.succeed("grep -qx Enabled=false /etc/xdg/kwalletrc")

      with subtest("the time zone is set automatically"):
          services_enabled("automatic-timezoned.service")
          # The time zone can be changed at runtime. /etc/localtime is not a link into the Nix store.
          machine.succeed("timedatectl set-timezone America/Denver")
          machine.succeed("test \"$(timedatectl show --property=Timezone --value)\" = America/Denver")

      with subtest("the applications are at the minimal level"):
          commands_exist("git", "kalk", "keepassxc", "mangohud", "vim")
          commands_missing(*${pythonList (gamingFree ++ productivityFree)})

      with subtest("the /mnt directory exists"):
          machine.succeed("test -d /mnt")
    '';
  };

  container-gaming-minimal = containerTest "container-gaming-minimal" {
    modules = [ self.nixosModules.gaming { nixsapos.gaming.enable = true; } ];
    testScript = ''
      with subtest("the minimal commands"):
          commands_exist("gamemoderun", "gamescope", "mangohud")
          commands_missing(*${pythonList (gamingFree ++ gamingUnfree)})

      with subtest("the services and settings"):
          machine.succeed("test -f /etc/gamemode.ini")
          services_enabled("inputplumber.service", "dmemcg-booster-system.service")
    '';
  };
  container-gaming-free = containerTest "container-gaming-free" {
    modules = [ self.nixosModules.gaming { nixsapos.gaming = { enable = true; selection = "free"; }; } ];
    testScript = ''
      with subtest("the free commands"):
          commands_exist(*${pythonList gamingFree})
          commands_missing(*${pythonList gamingUnfree})

      with subtest("the services"):
          services_enabled("ckb-next.service", "lactd.service")
          # Sunshine is a user service that is installed but does not start.
          machine.succeed("systemctl --global cat sunshine.service")
          machine.fail("systemctl --global is-enabled sunshine.service")

      with subtest("normal users can use Razer devices"):
          machine.succeed("id --name --groups nixsap | grep -qw openrazer")
    '';
  };
  container-gaming-unfree = containerTest "container-gaming-unfree" {
    modules = [
      self.nixosModules.gaming
      { nixsapos.gaming = { enable = true; selection = "unfree"; }; }
      # RetroDECK is a Flatpak, which needs XDG desktop portals. Plasma adds them on the image.
      { xdg.portal = { enable = true; extraPortals = [ pkgs.xdg-desktop-portal-gtk ]; config.common.default = "*"; }; }
      # The same remote name with the offline stand-in.
      ({ lib, ... }: { services.flatpak.remotes = lib.mkForce [ { name = "flathub"; location = "${testFlathub}/flathub.flatpakrepo"; } ]; })
    ];
    testScript = ''
      with subtest("the unfree commands"):
          commands_exist(*${pythonList (gamingFree ++ gamingUnfree)})

      with subtest("the services"):
          services_enabled("decky-loader.service")

      with subtest("RetroDECK is installed from the flathub remote"):
          machine.wait_until_succeeds("flatpak info --system net.retrodeck.retrodeck", timeout=120)
          machine.succeed("flatpak info --system --show-origin net.retrodeck.retrodeck | grep -qx flathub")
          # The install service finished without an error.
          machine.wait_until_succeeds("test \"$(systemctl show --property=ActiveState --value flatpak-managed-install.service)\" = inactive", timeout=60)
          machine.succeed("test \"$(systemctl show --property=Result --value flatpak-managed-install.service)\" = success")
    '';
  };

  container-graphics-foss = containerTest "container-graphics-foss" {
    modules = [ self.nixosModules.graphics-foss { nixsapos.graphicsFoss.enable = true; } ];
    testScript = ''
      with subtest("the graphics driver tools"):
          commands_exist("eglinfo", "glxinfo", "vkcube", "vulkaninfo")
    '';
  };

  container-homebrew = containerTest "container-homebrew" {
    modules = [ self.nixosModules.homebrew { nixsapos.homebrew.enable = true; } ];
    testScript = ''
      with subtest("the brew wrapper and prefix directory"):
          commands_exist("brew")
          machine.succeed("test -d /home/linuxbrew/.linuxbrew")
          machine.succeed("test \"$(stat -c %U /home/linuxbrew/.linuxbrew)\" = nixsap")
    '';
  };

  container-installer = containerTest "container-installer" {
    modules = [ self.nixosModules.installer { nixsapos.installer.enable = true; } ];
    testScript = ''
      with subtest("Calamares and helper tools are installed"):
          commands_exist("calamares", "efibootmgr", "nixsapos-install-prepare", "os-prober")

      with subtest("Calamares config and nixsapos-install module exist"):
          for path in [
              "/etc/calamares/settings.conf",
              "/etc/calamares/modules/partition.conf",
              "/etc/calamares/modules/mount.conf",
              "/etc/calamares/modules/shellprocess_prepare.conf",
              "/etc/calamares/modules/finished.conf",
              "/etc/calamares/modules/welcome.conf",
              "/etc/calamares/modules/nixsapos-install/module.desc",
              "/etc/calamares/modules/nixsapos-install/main.py",
          ]:
              machine.succeed(f"test -f {path}")

      with subtest("optional desktop shortcut exists and is never autostarted"):
          machine.succeed("test -f /home/nixsap/Desktop/nixsapos-installer.desktop")
          machine.succeed("grep -q 'Optional' /home/nixsap/Desktop/nixsapos-installer.desktop")
          machine.fail("ls /etc/xdg/autostart/*calamares* /etc/xdg/autostart/*installer* 2>/dev/null")
    '';
  };

  container-plasma = containerTest "container-plasma" {
    modules = [ self.nixosModules.plasma { nixsapos.plasma = { enable = true; passwordlessLogin = true; }; } ];
    testScript = ''
      with subtest("the desktop and its applications"):
          commands_exist("dolphin", "firefox-esr", "konsole", "startplasma-wayland")

      with subtest("the Flathub remote exists without a network"):
          machine.succeed("flatpak remotes --system --columns=name | grep -qx flathub")

      with subtest("members of nopasswdlogin log in and unlock without a password"):
          for service in ["kde", "plasmalogin"]:
              machine.succeed(f"grep -q 'pam_succeed_if.so user ingroup nopasswdlogin' /etc/pam.d/{service}")

      with subtest("the user service workarounds"):
          machine.succeed("systemctl --global cat drkonqi-coredump-pickup.service | grep -qx RuntimeMaxSec=infinity")
    '';
  };

  container-portable-hardware = containerTest "container-portable-hardware" {
    modules = [ self.nixosModules.portable-hardware { nixsapos.portableHardware.enable = true; } ];
    testScript = ''
      with subtest("the hardware services"):
          services_enabled("bluetooth.service", "tlp.service")
          machine.succeed("systemctl cat fprintd.service usbmuxd.service")
          commands_exist("idevice_id")

      with subtest("fingerprints work for sudo but not for the login"):
          machine.succeed("grep -q pam_fprintd.so /etc/pam.d/sudo")
          machine.fail("grep -q pam_fprintd.so /etc/pam.d/login")

      with subtest("FATX tools are installed"):
          commands_exist("fatx", "fsck.fatx", "fusefatx", "label.fatx", "mkfs.fatx", "unrm.fatx")

      with subtest("device hardware tools and DMI quirks are installed"):
          commands_exist("asusctl", "framework_tool", "inputmodule-control")
          machine.succeed("test -f /etc/libinput/local-overrides.quirks")
          machine.succeed("test -x /etc/systemd/system-sleep/msi-claw-wifi-sleep")

      with subtest("rpcbind is off (only NFSv4)"):
          machine.fail("systemctl is-enabled rpcbind.service rpcbind.socket")
          machine.succeed("test -z \"$(ss --listening --tcp --udp --numeric --no-header 'sport = :111')\"")
    '';
  };

  container-productivity-minimal = containerTest "container-productivity-minimal" {
    modules = [ self.nixosModules.productivity { nixsapos.productivity.enable = true; } ];
    testScript = ''
      with subtest("the minimal commands"):
          commands_exist("kalk", "keepassxc")
          commands_missing(*${pythonList (productivityFree ++ productivityUnfree)})
    '';
  };
  container-productivity-free = containerTest "container-productivity-free" {
    modules = [ self.nixosModules.productivity { nixsapos.productivity = { enable = true; selection = "free"; }; } ];
    testScript = ''
      with subtest("the free commands"):
          commands_exist(*${pythonList productivityFree})
          commands_missing(*${pythonList productivityUnfree})

      with subtest("the services"):
          services_enabled("clamav-freshclam.timer", "coolercontrold.service")
          # The scanning daemon uses about 1 GB of RAM, so only the virus database updater is on.
          machine.fail("systemctl is-enabled clamav-daemon.service")
    '';
  };
  container-productivity-unfree = containerTest "container-productivity-unfree" {
    modules = [ self.nixosModules.productivity { nixsapos.productivity = { enable = true; selection = "unfree"; }; } ];
    testScript = ''
      with subtest("the unfree commands"):
          commands_exist(*${pythonList (productivityFree ++ productivityUnfree)})
    '';
  };

  container-snap = containerTest "container-snap" {
    modules = [ self.nixosModules.snap { nixsapos.snap.enable = true; } ];
    testScript = ''
      with subtest("the snap command and systemd units"):
          commands_exist("snap")
          machine.succeed("systemctl is-enabled snapd.socket snapd.service")
    '';
  };
}
