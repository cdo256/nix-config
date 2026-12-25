{ lib, ... }:
{
  services = {
    borgbase.enable = true;
    # Makeda is managed over Tailscale; do not expose SSH or Tailscale's
    # optional direct-connection port on its public interface.
    openssh.openFirewall = false;
    tailscale.openFirewall = false;
    openssh.settings = {
      AuthenticationMethods = "publickey";
      KbdInteractiveAuthentication = false;
      PasswordAuthentication = lib.mkForce false;
    };
  };

  networking.firewall = {
    enable = true;
    allowedTCPPorts = [];
    allowedUDPPorts = [];
  };

  users = {
    mutableUsers = false;
    users = {
      root = {
        hashedPassword = "!";
        initialPassword = lib.mkForce null;
      };
      cdo = {
        extraGroups = [ "www" "nginx" ];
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
}
