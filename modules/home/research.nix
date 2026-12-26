{
  lib,
  ...
}:
{
  # Completion generation is unnecessary in the immutable guest image and
  # would otherwise make Home Manager activation depend on the Nix daemon.
  programs.fish.generateCompletions = false;

  # A research container cannot access host removable-media services.
  services.udiskie.enable = lib.mkForce false;
}
