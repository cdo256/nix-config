{ inputs, ... }:
{
  flake.overlays = {
    hyprland = inputs.hyprland.overlays.default;
    zed-extensions = inputs.zed-extensions.overlays.default;
  };
}
