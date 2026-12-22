{
  inputs,
  flake,
  args,
  ...
}:
let
  inherit (flake.lib) withDefaultPath;
  baseModules = [
    ./vars.nix
    ./email.nix
    inputs.sops-nix.homeManagerModules.sops
    inputs.stylix.homeModules.stylix
    "vars.nix"
    "base.nix"
    "direnv.nix"
    "fish.nix"
    "fs.nix"
    "git.nix"
    "jujutsu.nix"
    "opencode.nix"
    "onedrive.nix"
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
  modules = map (withDefaultPath "/modules/home") (args.modules.home ++ baseModules);
in
{
  imports = modules;
}
