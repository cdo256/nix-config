{
  self,
  inputs,
  config,
  ...
}:
{
  flake.systems.makeda = {
    type = "server";
    hostname = "makeda";
    arch = "x86_64-linux";
    os = "nixos";
    owner = "cdo";
    users = [ "cdo" ];
    graphical = false;
    packages.system = [
      "base.nix"
      "system.nix"
      "terminal.nix"
    ];
    packages.home = [
      "base.nix"
      "development.nix"
      "terminal.nix"
      "sysadmin.nix"
    ];
    modules.nixos = [
      ./nixos.nix
      ./hardware.nix
      ./boot.nix
      #./nginx.nix
      inputs.home-manager.nixosModules.home-manager
      inputs.sops-nix.nixosModules.sops
      "base.nix"
      "cdo/secrets.nix"
      "superuser.nix"
      "system-packages.nix"
      "hm.nix"
      "locale.nix"
      "nix.nix"
      "security.nix"
      "shell.nix"
      "unfree.nix"
      "borgbase.nix"
      "linode.nix"
      "incus.nix"
      #"netbird-server.nix"
      "users.nix"
      "fish.nix"
      "sshd.nix"
      "networking.nix"
    ];
    modules.home = [
      inputs.stylix.homeModules.stylix
    ];
  };

  flake.deploy.nodes.makeda = {
    hostname = "makeda";
    sshUser = "cdo";
    profiles.system = {
      user = "root";
      path = inputs.deploy-rs.lib.x86_64-linux.activate.nixos 
      	self.nixosConfigurations.makeda;
    };
  };
}
