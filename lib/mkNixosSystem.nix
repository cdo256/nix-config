{
  self,
  inputs,
  withSystem,
  ...
}:
host:
{
  type,
  arch,
  modules,
  owner,
  users,
  packages,
  hostname,
  container ? false,
  primaryDisplay ? null,
  graphical ? (!container && (type == "laptop" || type == "desktop")),
  args ? { },
  ...
}:
let
  inherit (inputs.nixpkgs.lib) nixosSystem;
  inherit (self.lib) withDefaultPath;
  nixosModules = map (withDefaultPath "/modules/nixos") modules.nixos ++ [ (self + "/devices.nix") ];
in
withSystem arch (
  { inputs', self', ... }:
  nixosSystem {
    system = null;
    modules = nixosModules ++ [
      {
        config.boot.isContainer = inputs.nixpkgs.lib.mkIf container (inputs.nixpkgs.lib.mkDefault true);
        config.args = {
          inherit
            type
            arch
            owner
            users
            hostname
            packages
            graphical
            container
            primaryDisplay
            modules
            ;
        };
        config._module.args = {
          inherit inputs;
          flake = self;
          flake' = self';
        }
        // inputs';
      }
    ];
  }
)
