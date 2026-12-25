{
  self,
  inputs,
  ...
}:
{
  perSystem =
    {
      self',
      pkgs,
      system,
      ...
    }:
    {
      devShells = {
        default = pkgs.mkShell {
          nativeBuildInputs = [
            pkgs.gnumake
            pkgs.sops
            pkgs.just
            pkgs.screen
            pkgs.restic
            self'.packages.python-utils
            self'.packages.home-manager
            inputs.plasma-manager.packages.${system}.rc2nix
          ];
        };
        python-utils =
          let
            python = pkgs.python3.withPackages (ps: [
              ps.setuptools
              ps.pyyaml
              ps.pypandoc
              pkgs.pandoc
              pkgs.sops
            ]);
          in
          pkgs.mkShell {
            inputsFrom = [ self'.packages.python-utils ];
            packages = [
              python
            ];
            shellHook = ''
              export PYTHONPATH=${toString self}/packages/python-utils/src:$PYTHONPATH
              echo "Development mode with your source tree available"
            '';
          };
        research = pkgs.mkShell {
          packages = [
            (pkgs.agda.withPackages (ps: [
              ps.standard-library
            ]))
            pkgs.lean4
            pkgs.texliveSmall
            pkgs.texlivePackages.latexmk
            pkgs.python3
            pkgs.uv
            pkgs.ruff
            pkgs.pyright
            pkgs.git
            pkgs.git-lfs
          ];
          shellHook = ''
            echo "Research environment: Agda, Lean/Lake, LaTeX, and Python"
          '';
        };
      };
    };
}
