{ pkgs, ... }:
[
  pkgs.ifuse
  pkgs.usbmuxd
  pkgs.cryptsetup
  pkgs.age
  pkgs.sops
  pkgs.age-plugin-yubikey
  pkgs.yubikey-agent
]
