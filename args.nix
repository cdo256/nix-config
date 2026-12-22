{ self, inputs, ... }:
{
  systems = [
    "x86_64-linux"
  ];
  perSystem =
    { system, ... }:
    {
      _module.args = {
        pkgs = import inputs.nixpkgs {
          inherit system;
          config = {
            allowUnfree = true;
            allowUnsupportedSystem = true;
          };
          overlays = [
            self.overlays.zed-extensions
            (
              final: prev:
              let
                bitwardenPkgs = inputs.nixpkgs-bitwarden.legacyPackages.${system};
              in
              {
                bitwarden-cli = bitwardenPkgs.bitwarden-cli;
                bitwarden-desktop = bitwardenPkgs.bitwarden-desktop;
                bitwarden-menu = bitwardenPkgs.bitwarden-menu;
              }
            )
          ];
        };
      };
    };
}
