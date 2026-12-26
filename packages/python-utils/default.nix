{
  pkgs,
  ...
}:
let
  python = pkgs.python3;
in
python.pkgs.buildPythonPackage rec {
  pname = "python-utils";
  version = "0.1.0";
  src = ./.;

  pyproject = true;

  build-system = with python.pkgs; [
    setuptools
  ];

  dependencies = with python.pkgs; [
    pkgs.pandoc
    pkgs.sops
    pypandoc
    pyyaml
    gitpython
  ];

  # does not contain any tests
  doCheck = false;
  pythonImportsCheck = [ "incusdo" ];

  meta = {
    description = "Christina's Python Utils";
  };
}
