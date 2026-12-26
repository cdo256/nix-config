{
  self,
  inputs,
  withSystem,
  ...
}@inputs':
{
  username,
  manifests,
  container ? (args.container or false),
  graphical ? (!container && (args.graphical or true)),
  modules ? [ ],
  args ? { },
  arch,
  ...
}:
let
  inherit (self.lib) withDefaultPath;
in
withSystem arch (
  { pkgs, self', ... }:
  {
    extraSpecialArgs = {
      inherit inputs;
      args = args // { inherit container graphical; };
      flake = self;
      flake' = self';
    };
    modules = map (withDefaultPath "/modules/home") modules;
    inherit pkgs;
  }
)
