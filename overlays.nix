{ inputs, ... }:
{
  flake.overlays = {
    hyprland = inputs.hyprland.overlays.default;
    mesa = final: prev: rec {
      mesa = inputs.nixpkgs-24-11.legacyPackages.${final.stdenv.hostPlatform.system}.mesa;
    };
    #nh = inputs.nh.overlays.default;
    zed-extensions = inputs.zed-extensions.overlays.default;
  };
}
