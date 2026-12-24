{ config, lib, ... }:

let
  cfg = config.nixsapos.snap;
in
{
  options.nixsapos.snap.enable = lib.mkEnableOption "Snap package manager support (snapd)";

  config = lib.mkIf cfg.enable {
    services.snap.enable = true;
  };
}
