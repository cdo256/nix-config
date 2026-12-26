{ modulesPath, pkgs, ... }:
{
  imports = [ (modulesPath + "/virtualisation/lxc-container.nix") ];

  system.stateVersion = "26.11";
  system.installer.channel.enable = false;
  installer.cloneConfig = false;
  documentation.enable = false;

  networking.useNetworkd = true;
  networking.useDHCP = true;
  networking.useHostResolvConf = false;
  services.openssh.enable = false;
  services.getty.helpLine = "";

  users.mutableUsers = false;
  # Operators enter through Incus; guest passwords and SSH are disabled.
  users.allowNoPasswordLogin = true;
  users.users = {
    root.initialHashedPassword = "!";
    research = {
      isNormalUser = true;
      uid = 1000;
      group = "research";
      homeMode = "0700";
      hashedPassword = "!";
    };
  };
  users.groups.research.gid = 1000;
  security.sudo.enable = false;

  nix = {
    daemon.enable = false;
    settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
  };

  environment.systemPackages = [
    pkgs.git
    pkgs.opencode
  ];
}
