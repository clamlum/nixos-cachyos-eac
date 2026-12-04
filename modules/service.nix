{ lib, config, ... }:
let
  cfg = config.cachyosEac.service;
in
{
  options.cachyosEac.service = {
    enable = lib.mkEnableOption "Fixes for EAC Service";
  };

  config = lib.mkIf cfg.enable {
    # EasyAntiCheat_EOS_Setup installs its binary and systemd units into FHS paths
    # without creating missing parent directories.
    systemd.tmpfiles.rules = [
      "d /usr/lib 0755 root root -"
      "d /usr/lib/systemd 0755 root root -"
      "d /usr/lib/systemd/system 0755 root root -"
      "d /usr/local 0755 root root -"
      "d /usr/local/bin 0755 root root -"
    ];
  };
}
