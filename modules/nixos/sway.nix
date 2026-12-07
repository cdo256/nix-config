# Derived from https://github.com/jvanbruegge/nix-config/tree/master/sway
{ pkgs, ... }:
{
  programs.sway = {
    enable = true;
  };
  xdg.portal = {
    enable = true;
    wlr = {
      enable = true;
      settings.screencast = {
        max_fps = 30;
        chooser_type = "dmenu";
        chooser_cmd = "${pkgs.wofi}/bin/wofi --dmenu --prompt 'Select monitor'";
      };
    };
    extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
    configPackages = [ pkgs.gnome-session ];
  };
  services.pipewire.enable = true;
  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
  };
  hardware.graphics = {
    enable = true;
    enable32Bit = true;
  };

  security.pam.services.swaylock = { };
}
