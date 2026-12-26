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
    userModule = flake + "/users/cdo";
    arch = pkgs.stdenv.hostPlatform.system;
    container = true;
    variant = "research";
    args = {
      packages.home = [
        "development.nix"
        "terminal.nix"
      ];
      modules.home = [ ];
    };
  };
  homeFiles = "${config.home-manager.users.cdo.home.activationPackage}/home-files";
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
    useGlobalPkgs = false;
    useUserPackages = true;
    inherit (home) extraSpecialArgs;
    users.cdo = {
      imports = home.modules;
    };
  };

  # Home Manager activation is installed directly because the image already
  # contains its generated files. The guest still runs its own Nix daemon for
  # project flakes and direnv; no host Nix socket is exposed.
  systemd.services.home-manager-cdo.enable = false;
  systemd.services.install-home-manager-cdo = {
    description = "Install the cdo Home Manager file tree";
    wantedBy = [ "multi-user.target" ];
    after = [ "local-fs.target" ];
    before = [ "getty.target" ];
    serviceConfig.Type = "oneshot";
    serviceConfig.RemainAfterExit = true;
    script = ''
      install -d -m 0700 -o cdo -g cdo /home/cdo
      cp -a --no-preserve=ownership ${homeFiles}/. /home/cdo/
      chown -R cdo:cdo /home/cdo
      find /home/cdo -type d -exec chmod u+rwx {} +
    '';
  };

  nix = {
    daemon.enable = true;
    # Incus nesting is disabled, so the guest cannot create Nix's nested
    # sandbox namespaces. The guest itself remains the isolation boundary.
    settings.sandbox = false;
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
  ] ++ config.home-manager.users.cdo.home.packages;
}
