{ config, lib, pkgs, ... }:
{
  services = {
    borgbase.enable = true;
    netdata.enable = true;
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
    # Allow deployment confirmation over Tailscale with the nftables firewall.
    interfaces.tailscale0.allowedTCPPorts = config.services.openssh.ports;
  };

  users = {
    mutableUsers = false;
    groups.ai-runner = {};
    users = {
      ai-runner = {
        description = "Unprivileged AI service account";
        group = "ai-runner";
        home = "/var/lib/ai-runner";
        createHome = true;
        isSystemUser = true;
        shell = "${pkgs.shadow}/bin/nologin";
        hashedPassword = "!";
      };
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
