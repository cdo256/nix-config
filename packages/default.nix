{
  self,
  inputs,
  ...
}:
{
  perSystem =
    { system, pkgs, ... }:
    let
      nixDev = inputs.nixpkgs.lib.nixosSystem {
        modules = [
          inputs.home-manager.nixosModules.home-manager
          ../images/nix-dev.nix
          { nixpkgs.hostPlatform = system; }
        ];
        specialArgs.flake = self;
      };
      inherit (nixDev.config.system.build) metadata tarball;
    in
    {
      packages = {
        home-manager = inputs.home-manager.packages.${system}.default;
        deploy-rs = inputs.deploy-rs.packages.${system}.deploy-rs;
        files = pkgs.callPackage ./files.nix { };
        python-utils = pkgs.callPackage ./python-utils { };
        sc-im = pkgs.sc-im.overrideAttrs { xlsSupport = true; };
        just-agda = inputs.just-agda.packages.${system}.default;
        git-reflection = inputs.git-reflection.packages.${system}.default;
        opencode-dir = pkgs.callPackage ./opencode.nix { };
        nix-dev = pkgs.runCommand "nix-dev-incus-image" { } ''
          mkdir -p "$out"
          ln -s ${metadata}/tarball/*.tar.xz "$out/metadata.tar.xz"
          ln -s ${tarball}/tarball/*.tar.xz "$out/rootfs.tar.xz"
        '';
      };
    };
}
