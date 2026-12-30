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
  primaryDisplay ? null,
  graphical ? (!container && (args.graphical or true)),
  variant ? (args.variant or "default"),
  userModule ? null,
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
      args = args // {
        inherit arch container graphical primaryDisplay variant;
      };
      flake = self;
      flake' = self';
    };
    modules =
      (inputs.nixpkgs.lib.optional (userModule != null) userModule)
      ++ map (withDefaultPath "/modules/home") modules;
    inherit pkgs;
  }
)
