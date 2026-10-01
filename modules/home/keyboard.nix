{
  pkgs,
  args,
  flake,
  lib,
  ...
}:
let
  inherit (lib) concatMapStringsSep;

  files = flake.packages.${args.arch}.files;

  logicMappings = [
    {
      trigger = "all";
      unicode = "∀";
      latex = "\\forall";
    }
    {
      trigger = "ex";
      unicode = "∃";
      latex = "\\exists";
    }
    {
      trigger = "to";
      unicode = "→";
      latex = "\\rightarrow";
    }
    {
      trigger = "imp";
      unicode = "⇒";
      latex = "\\Rightarrow";
    }
    {
      trigger = "eq";
      unicode = "≡";
      latex = "\\equiv";
    }
    {
      trigger = "def";
      unicode = "≜";
      latex = "\\triangleq";
    }
    {
      trigger = "in";
      unicode = "∈";
      latex = "\\in";
    }
    {
      trigger = "nin";
      unicode = "∉";
      latex = "\\notin";
    }
    {
      trigger = "nat";
      unicode = "ℕ";
      latex = "\\mathbb{N}";
    }
    {
      trigger = "int";
      unicode = "ℤ";
      latex = "\\mathbb{Z}";
    }
    {
      trigger = "top";
      unicode = "⊤";
      latex = "\\top";
    }
    {
      trigger = "bot";
      unicode = "⊥";
      latex = "\\bot";
    }
    {
      trigger = "qed";
      unicode = "∎";
      latex = "\\blacksquare";
    }
  ];

  mkTableSource =
    field:
    pkgs.writeText "logic-${field}.txt" ''
      键码=\abcdefghijklmnopqrstuvwxyz
      码长=16
      [数据]
      ${concatMapStringsSep "\n" (entry: "\\${entry.trigger} ${entry.${field}}") logicMappings}
    '';

  mkTableDict =
    name: source:
    pkgs.runCommandLocal "${name}.main.dict" { nativeBuildInputs = [ pkgs.libime ]; } ''
      libime_tabledict "${source}" "$out"
    '';

  mkInputMethod =
    {
      id,
      name,
      label,
      dict,
    }:
    pkgs.writeText "${id}.conf" ''
      [InputMethod]
      Name=${name}
      Icon=input-keyboard
      Label=${label}
      LangCode=en
      Addon=table
      Configurable=True

      [Table]
      File=${dict}
      OrderPolicy=No
      AutoSelect=True
      AutoSelectLength=-1
      NoMatchAutoSelectLength=1
      CommitRawInput=True
      ExactMatch=True
      Hint=False
      UseFullWidth=False
      PageSize=5
      CandidateLayoutHint=Vertical

      [Table/EndKey]
      0=Tab
    '';

  unicodeTable = mkTableDict "logic-unicode" (mkTableSource "unicode");
  latexTable = mkTableDict "logic-latex" (mkTableSource "latex");

  unicodeInputMethod = mkInputMethod {
    id = "logic-unicode";
    name = "Logic Unicode";
    label = "U";
    dict = unicodeTable;
  };

  latexInputMethod = mkInputMethod {
    id = "logic-latex";
    name = "Logic LaTeX";
    label = "L";
    dict = latexTable;
  };

  fcitxInputMode = pkgs.writeShellScriptBin "fcitx-input-mode" ''
    set -eu

    remote="${pkgs.fcitx5}/bin/fcitx5-remote"
    notify="${pkgs.libnotify}/bin/notify-send"

    current_mode() {
      case "$($remote -n 2>/dev/null || true)" in
        logic-unicode) printf 'unicode\n' ;;
        logic-latex) printf 'latex\n' ;;
        *) printf 'application\n' ;;
      esac
    }

    if [ "''${1:-current}" = current ]; then
      current_mode
      exit 0
    fi

    if ! $remote --check >/dev/null 2>&1; then
      printf 'fcitx5 is not running\n' >&2
      exit 1
    fi

    case "$1" in
      application)
        input_method="keyboard-us"
        label="Application"
        ;;
      unicode)
        input_method="logic-unicode"
        label="Unicode"
        ;;
      latex)
        input_method="logic-latex"
        label="LaTeX"
        ;;
      *)
        printf 'usage: %s <application|unicode|latex|current>\n' "$0" >&2
        exit 2
        ;;
    esac

    $remote -o >/dev/null 2>&1 || true
    $remote -s "$input_method"
    $notify "Input mode" "$label"
  '';
in
{
  home.packages = [ fcitxInputMode ];

  home.file = {
    ".XCompose".source = "${files}/xcompose";

    ".config/fcitx5/profile".text = ''
      [Groups/0]
      Name="Logic"
      Default Layout=us
      DefaultIM=keyboard-us

      [Groups/0/Items/0]
      Name=keyboard-us
      Layout=

      [Groups/0/Items/1]
      Name=logic-unicode
      Layout=

      [Groups/0/Items/2]
      Name=logic-latex
      Layout=

      [GroupOrder]
      0="Logic"
    '';

    ".local/share/fcitx5/inputmethod/logic-unicode.conf".source = unicodeInputMethod;
    ".local/share/fcitx5/inputmethod/logic-latex.conf".source = latexInputMethod;
  };

  i18n.inputMethod = {
    enable = true;
    type = "fcitx5";
    fcitx5.addons = with pkgs; [
      fcitx5-gtk # Crucial for Chrome/Electron
      qt6Packages.fcitx5-chinese-addons
      qt6Packages.fcitx5-configtool
    ];
  };

  # Fcitx5 automatically sets the correct variables, but you can force them to be safe:
  home.sessionVariables = {
    GTK_IM_MODULE = "fcitx";
    QT_IM_MODULE = "fcitx";
    XMODIFIERS = "@im=fcitx";
  };
}
