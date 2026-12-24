{ pkgs, config, inputs, ... }:
{
  nix = {
    package = pkgs.lixPackageSets.stable.lix;
    distributedBuilds = true;
    buildMachines = [
      {
        hostName = "eu.nixbuild.net";
        system = "x86_64-linux";
        maxJobs = 100;
        supportedFeatures = [
          "benchmark"
          "big-parallel"
        ];
      }
    ];
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      warn-dirty = false;
    };
    extraOptions = ''
      !include ${config.sops.secrets.nixos-github-token.path}
      '';
  };
  programs.ssh = {
    extraConfig = ''
      Host eu.nixbuild.net
        ServerAliveInterval 60
        IdentityFile /etc/nix/nixbuild-key
    '';
    knownHosts.nixbuild = {
      hostNames = [ "eu.nixbuild.net" ];
      publicKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPIQCZc54poJ8vqawd8TraNryQeJnvH1eLpIDgbiqymM";
    };
  };
  sops.secrets.nixos-github-token = {
    sopsFile = "${inputs.secrets}/hosts/${config.networking.hostName}.yaml";
    owner = "root";
    group = "users";
    mode = "0440";
    restartUnits = [ "nix-daemon.service" ];
  };
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
    persistent = true;
    randomizedDelaySec = "1h";
  };

  # nix.gc does not reliably find these per-user XDG profiles.
  systemd.services.prune-cdo-nix-profiles = {
    description = "Prune old Nix profile generations for cdo";

    # Run immediately before the ordinary Nix garbage collector.
    before = [ "nix-gc.service" ];
    requiredBy = [ "nix-gc.service" ];

    path = [ pkgs.nix ];

    serviceConfig = {
      Type = "oneshot";
      User = "cdo";
    };

    script = ''
      for profile in \
        /home/cdo/.local/state/nix/profiles/home-manager \
        /home/cdo/.local/state/nix/profiles/profile
      do
        if test -e "$profile"; then
          nix profile wipe-history \
            --profile "$profile" \
            --older-than 14d
        fi
      done
    '';
  };
}
