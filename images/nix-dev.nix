{
  config,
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
  fishFiles = "${config.home-manager.users.cdo.home.activationPackage}/home-files/.config/fish";
in
{
  imports = [ (modulesPath + "/virtualisation/lxc-container.nix") ];

  system.stateVersion = "26.11";
  system.installer.channel.enable = false;
  installer.cloneConfig = false;
  documentation.enable = false;

  # Keep the hostname that Incus sets from the instance name.
  networking.hostName = "";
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
      programs.fish.generateCompletions = false;
    };
  };

  # Home Manager activation requires a daemon. Install its generated Fish
  # files directly, leaving the directory writable for Fish's own state.
  systemd.services.home-manager-cdo.enable = false;
  systemd.tmpfiles.rules = [
    "d /home/cdo/.config 0700 cdo cdo -"
    "d /home/cdo/.config/fish 0700 cdo cdo -"
    "d /home/cdo/.config/fish/functions 0700 cdo cdo -"
    "L /home/cdo/.config/fish/config.fish - - - - ${fishFiles}/config.fish"
    "L /home/cdo/.config/fish/functions/fish_prompt.fish - - - - ${fishFiles}/functions/fish_prompt.fish"
    "L /home/cdo/.config/fish/functions/cdo-list-used-nix-pkgs.fish - - - - ${fishFiles}/functions/cdo-list-used-nix-pkgs.fish"
  ];

  nix = {
    daemon.enable = false;
    settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
  };

  environment.systemPackages = [
    pkgs.fd
    pkgs.git
    pkgs.opencode
    pkgs.ripgrep
    flake.packages.${pkgs.stdenv.hostPlatform.system}.just-agda
  ];
}
