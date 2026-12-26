{
  flake,
  modulesPath,
  pkgs,
  ...
}:
let
  home = flake.lib.mkHomeConfiguration {
    username = "cdo";
    manifests = [ ];
    arch = pkgs.stdenv.hostPlatform.system;
    container = true;
    modules = [ "fish.nix" ];
  };
in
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
    cdo = {
      isNormalUser = true;
      uid = 1000;
      group = "cdo";
      homeMode = "0700";
      hashedPassword = "!";
      shell = pkgs.fish;
    };
  };
  users.groups.cdo.gid = 1000;
  security.sudo.enable = false;
  programs.fish.enable = true;

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    inherit (home) extraSpecialArgs;
    users.cdo = {
      imports = home.modules;
      home.stateVersion = "26.11";
      # The system closure retains this generation; activation needs no daemon.
      home.activationGenerateGcRoot = false;
    };
  };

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
