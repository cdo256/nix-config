{ pkgs, self', ... }:
[
  pkgs.nixfmt
  pkgs.jq
  pkgs.just
  pkgs.git
  pkgs.git-lfs
  pkgs.lazygit
  pkgs.git-imerge
  pkgs.git-filter-repo
  pkgs.gh
  pkgs.gitleaks
  pkgs.mergiraf
  pkgs.neovim
  pkgs.delta
  pkgs.cloc
  pkgs.nixd # Nix language server
  #pkgs.zed-editor-fhs
  self'.packages.just-agda
  self'.packages.git-reflection

  # Less used
  pkgs.vscodium
  pkgs.emacs

  # Trying
  pkgs.jujutsu # 'better' git
  pkgs.wprs # Wayland application forwarding
]
