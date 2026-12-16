{
  boot.loader = {
    systemd-boot.enable = true;
    efi = {
      efiSysMountPoint = "/efi";
      canTouchEfiVariables = false;
    };
  };
}
