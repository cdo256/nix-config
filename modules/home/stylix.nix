{ lib, osConfig ? { }, ... }:
lib.optionalAttrs (osConfig ? stylix) {
  # Prevent conflict with the system stylix module.
  stylix.autoEnable = false;
  stylix.targets.wayprompt.enable = false;
}
