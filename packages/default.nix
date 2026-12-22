{
  self,
  inputs,
  ...
}:
{
  perSystem =
    { system, pkgs, ... }:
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
      };
    };
}
