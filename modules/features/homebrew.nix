{ config, lib, pkgs, ... }:

let
  cfg = config.nixsapos.homebrew;
  normalUsers = lib.attrNames (lib.filterAttrs (_: user: user.isNormalUser) config.users.users);
  owner = if cfg.user != null then cfg.user else lib.findFirst (_: true) null normalUsers;
  toolPath = lib.makeBinPath (with pkgs; [
    bash
    bzip2
    coreutils
    curl
    findutils
    gawk
    git
    gnugrep
    gnused
    gnutar
    gzip
    openssh
    patch
    unzip
    util-linux
    which
    xz
  ]);
  brewWrapper = pkgs.writeShellScriptBin "brew" ''
    set -euo pipefail
    prefix="${cfg.prefix}"
    repo="$prefix/Homebrew"

    if [ ! -x "$repo/bin/brew" ]; then
      echo "Bootstrapping Homebrew in $prefix..."
      ${pkgs.coreutils}/bin/mkdir -p "$prefix/bin" "$prefix/Cellar" "$prefix/Caskroom"
      ${pkgs.git}/bin/git clone --depth=1 https://github.com/Homebrew/brew "$repo"
    fi

    export HOMEBREW_PREFIX="$prefix"
    export HOMEBREW_CELLAR="$prefix/Cellar"
    export HOMEBREW_REPOSITORY="$repo"
    export HOMEBREW_CURL_PATH="${pkgs.curl}/bin/curl"
    export HOMEBREW_GIT_PATH="${pkgs.git}/bin/git"
    export PATH="$PATH:$prefix/bin:$prefix/sbin:${toolPath}"

    exec "$repo/bin/brew" "$@"
  '';
in
{
  options.nixsapos.homebrew = {
    enable = lib.mkEnableOption "Homebrew (Linuxbrew) package manager support";
    prefix = lib.mkOption {
      type = lib.types.str;
      default = "/home/linuxbrew/.linuxbrew";
      description = "Directory where Homebrew is installed.";
    };
    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "User who owns the Homebrew prefix. Defaults to the first normal user.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !(lib.elem (dirOf cfg.prefix) [
          "/" "/bin" "/boot" "/dev" "/etc" "/home" "/lib" "/lib64" "/mnt"
          "/nix" "/opt" "/proc" "/root" "/run" "/sbin" "/srv" "/sys" "/tmp" "/usr" "/var"
        ]);
        message = "nixsapos.homebrew.prefix parent (${dirOf cfg.prefix}) cannot be a system directory.";
      }
    ];

    environment.systemPackages = [ brewWrapper ];
    # Append so the wrapper stays ahead of $prefix/bin/brew and keeps Nix tool paths intact.
    environment.extraInit = ''
      if [ -d "${cfg.prefix}/bin" ]; then
        export PATH="$PATH:${cfg.prefix}/bin:${cfg.prefix}/sbin"
      fi
    '';

    systemd.tmpfiles.rules = lib.optionals (owner != null) [
      "d ${dirOf cfg.prefix} 0755 ${owner} - -"
      "d ${cfg.prefix} 0755 ${owner} - -"
    ];
  };
}
