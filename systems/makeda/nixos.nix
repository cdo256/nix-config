{ lib, ... }:
{
  services = {
    borgbase.enable = true;
    openssh.settings = {
      AuthenticationMethods = "publickey";
      KbdInteractiveAuthentication = false;
      PasswordAuthentication = lib.mkForce false;
    };
  };

  users = {
    mutableUsers = false;
    users = {
      root = {
        hashedPassword = "!";
        initialPassword = lib.mkForce null;
      };
      cdo = {
        extraGroups = [ "nginx" ];
        hashedPassword = "!";
        initialPassword = lib.mkForce null;
      };
    };
  };

  system.autoUpgrade = {
    enable = true;
    flake = "github:cdo256/nix-config#makeda";
    flags = [ "--refresh" ];
    dates = "daily";
    randomizedDelaySec = "45min";
    allowReboot = true;
    rebootWindow = {
      lower = "03:00";
      upper = "05:00";
    };
  };
  users.groups.www = {};
  users.users.cdo.extraGroups = ["www"];
}
