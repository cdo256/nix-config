{
  networking.nftables.enable = true;

  # Incus is the workspace runtime for isolated research instances.
  # Instance creation and delegation remain a later, reviewed step.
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
          name = "default";
          driver = "dir";
          config.source = "/var/lib/incus/storage-pools/default";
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
              pool = "default";
              type = "disk";
            };
          };
        }
        {
          name = "qit-01-net";
          devices = {
            adapter = {
              connect = "tcp:127.0.0.1:8443";
              listen = "tcp:100.83.79.10:8443";
              type = "proxy";
            };
          };
        }
      ];
    };
  };
}
