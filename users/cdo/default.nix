{
  inputs,
  flake,
  args,
  lib,
  ...
}:
let
  inherit (flake.lib) withDefaultPath;
  variantModules = {
    default = [ ];
    research = [ "research.nix" ];
  };
  selectedVariant = args.variant or "default";
  baseModules = [
    ./vars.nix
    ./email.nix
    inputs.sops-nix.homeManagerModules.sops
    "vars.nix"
    "base.nix"
    "direnv.nix"
    "fish.nix"
    "fs.nix"
    "git.nix"
    "jujutsu.nix"
    "opencode.nix"
    "packages.nix"
    "readline.nix"
    "ranger.nix"
     "sops.nix"
     "stylix.nix"
     "keyboard.nix"
  ]
  ++ (
    if args.graphical then
      [
        "chromium.nix"
        "sway.nix"
        "waybar.nix"
        "wofi.nix"
        inputs.zed-extensions.homeManagerModules.default
        #inputs.plasma-manager.homeManagerModules.plasma-manager
        #"plasma.nix"
        "zed.nix"
      ]
    else
      [ ]
  );
  modules =
    map (withDefaultPath "/modules/home") (
      args.modules.home
      ++ baseModules
      ++ (variantModules.${selectedVariant} or (throw "Unknown cdo Home Manager variant: ${selectedVariant}"))
    );
in
{
  imports = modules;
}
