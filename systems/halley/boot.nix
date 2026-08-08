{ config, lib, ... }:
let
  inherit (lib) mkIf;
in
{
  config.boot = {
    loader.grub = {
      enable = false;
      efiSupport = true;
      efiInstallAsRemovable = true;
      device = "nodev";
      #useOSProber = true;
      enableCryptodisk = true;
    };
    loader.systemd-boot.enable = true;
    loader.efi = {
      efiSysMountPoint = "/boot";
      canTouchEfiVariables = false;
    };
    initrd = {
      luks.devices = {
        "root" = { };
        "swap" = { };
      };
      # No keyfile
      secrets = { };
    };
  };
}
