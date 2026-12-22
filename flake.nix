{
  description = "Nixos config flake";

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [ ./outputs.nix ];
    };

  inputs = {
    nixpkgs = {
      #url = "path:/home/cdo/src/nixpkgs-mutix";
      type = "github";
      owner = "NixOS";
      repo = "nixpkgs";
      ref = "nixos-unstable";
      #ref = "mutix"; # following nixos-unstable.
    };
    nixpkgs-bitwarden.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts = {
      type = "github";
      owner = "hercules-ci";
      repo = "flake-parts";
      ref = "main";
    };
    deploy-rs.url = "github:serokell/deploy-rs";
    home-manager = {
      #url = "path:/home/cdo/src/home-manager";
      type = "github";
      owner = "nix-community";
      repo = "home-manager";
      #ref = "nixos-unsable";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      type = "github";
      owner = "Mic92";
      repo = "sops-nix";
      ref = "master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    secrets = {
      url = "path:/home/cdo/.local/secure/mutix";
      #type = "github";
      #owner = "cdo256";
      #repo = "private";
      #ref = "main";
      #flake = false;
    };
    stylix = {
      type = "github";
      owner = "cdo256";
      repo = "stylix";
      ref = "master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    zed-extensions = {
      type = "github";
      owner = "DuskSystems";
      repo = "nix-zed-extensions";
      ref = "main";
    };
    plasma-manager = {
      type = "github";
      owner = "nix-community";
      repo = "plasma-manager";
      ref = "trunk";
    };
    just-agda = {
      type = "github";
      owner = "cdo256";
      repo = "just-agda";
      ref = "main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    git-reflection = {
      type = "github";
      owner = "cdo256";
      repo = "git-reflection";
      ref = "main";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
}
