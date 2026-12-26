{
  networking.nftables.enable = true;
  # DHCP and DNS for guests on the managed bridge.
  networking.firewall.interfaces.incusbr0 = {
    allowedTCPPorts = [ 53 ];
    allowedUDPPorts = [ 53 67 ];
  };

  virtualisation.incus = {
    enable = true;
    preseed = {
      networks = [
        {
          name = "incusbr0";
          type = "bridge";
          config = {
            "ipv4.address" = "10.0.100.1/24";
            "ipv4.nat" = "true";
            "ipv6.address" = "none";
          };
        }
      ];
      storage_pools = [
        {
          name = "research";
          driver = "dir";
        }
      ];
      profiles = [
        {
          name = "research";
          config = {
            "security.privileged" = "false";
            "security.nesting" = "false";
            "boot.autostart" = "false";
            "limits.cpu" = "2";
            "limits.memory" = "2GiB";
          };
          devices = {
            eth0 = {
              name = "eth0";
              network = "incusbr0";
              type = "nic";
            };
            root = {
              path = "/";
              pool = "research";
              type = "disk";
            };
          };
        }
      ];
    };
  };
}
