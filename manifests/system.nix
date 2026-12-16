{ pkgs, ... }:
[
  pkgs.ifuse
  pkgs.usbmuxd
  pkgs.age
  pkgs.sops
  pkgs.age-plugin-yubikey
  pkgs.yubikey-agent
  pkgs.docker
]
