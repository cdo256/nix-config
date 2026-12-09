{ config, pkgs, ... }:
{
  home.packages = [ pkgs.onedrive ];

  home.file.".config/onedrive/config".text = ''
    sync_dir = "${config.home.homeDirectory}/nod"
  '';

  systemd.user.services.onedrive = {
    Install.WantedBy = [ "default.target" ];
    Unit.Description = "OneDrive sync client";
    Service = {
      ExecStart = "${pkgs.onedrive}/bin/onedrive --monitor";
      Restart = "on-failure";
      RestartSec = "30s";
    };
  };
}
