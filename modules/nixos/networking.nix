{
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;
  services = {
    avahi = {
      enable = true;
      nssmdns4 = true;
    };
    openssh.enable = true;
    tailscale.enable = true;
  };
}
