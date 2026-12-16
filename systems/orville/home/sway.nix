{ pkgs, ... }:
let
  swaymsg = "${pkgs.sway}/bin/swaymsg";
  swaymon = pkgs.writeShellScriptBin "swaymon" ''
    set -eu

    usage() {
      printf '%s\n' \
        'usage: swaymon external {right|left|up|down|enable|disable|dup}' >&2
      exit 2
    }

    outputs="$(${swaymsg} -t get_outputs)"
    active_external="$(${pkgs.jq}/bin/jq -r '
      first(.[] | select(.active and .name != "eDP-1") | .name) // empty
    ' <<< "$outputs")"
    any_external="$(${pkgs.jq}/bin/jq -r '
      first(.[] | select(.active and .name != "eDP-1") | .name)
      // first(.[] | select(.name != "eDP-1") | .name)
      // empty
    ' <<< "$outputs")"
    state_file="''${XDG_RUNTIME_DIR:-/tmp}/swaymon-duplicate-workspaces"

    move_workspaces() {
      target=$1
      while IFS= read -r workspace; do
        [ -n "$workspace" ] || continue
        ${swaymsg} workspace "$workspace"
        ${swaymsg} move workspace to output "$target"
      done < "$state_file"
    }

    [ ''${1:-} = external ] || usage
    action=''${2:-}

    case "$action" in
      enable|disable)
        [ -n "$any_external" ] || {
          printf '%s\n' 'No external output found.' >&2
          exit 1
        }
        exec ${swaymsg} output "$any_external" "$action"
        ;;
      dup)
        if ${pkgs.procps}/bin/pgrep -x wl-mirror >/dev/null; then
          ${pkgs.procps}/bin/pkill -x wl-mirror
          if [ -f "$state_file" ]; then
            move_workspaces "$any_external"
            ${pkgs.coreutils}/bin/rm -f "$state_file"
          fi
          exec ${swaymsg} focus output eDP-1
        fi
        [ -n "$active_external" ] || {
          printf '%s\n' 'No active external output found.' >&2
          exit 1
        }
        ${pkgs.jq}/bin/jq -r --arg output "$active_external" \
          '.[] | select(.output == $output) | .name' \
          <<< "$(${swaymsg} -t get_workspaces)" > "$state_file"
        move_workspaces eDP-1
        ${pkgs.coreutils}/bin/nohup ${pkgs.wl-mirror}/bin/wl-mirror \
          --fullscreen-output "$active_external" eDP-1 >/dev/null 2>&1 &
        ${pkgs.coreutils}/bin/sleep 0.2
        exec ${swaymsg} focus output eDP-1
        ;;
      right|left|up|down)
        [ -n "$active_external" ] || {
          printf '%s\n' 'No active external output found.' >&2
          exit 1
        }
        read -r edp_width edp_height external_width external_height <<< "$(${pkgs.jq}/bin/jq -r --arg external "$active_external" '
          (first(.[] | select(.name == "eDP-1") | .rect) // {}) as $edp
          | (first(.[] | select(.name == $external) | .rect) // {}) as $external
          | [$edp.width, $edp.height, $external.width, $external.height]
          | @tsv
        ' <<< "$outputs")"

        ${swaymsg} output eDP-1 pos 0 0
        case "$action" in
          right) x=$edp_width; y=0 ;;
          left) x=$((0 - external_width)); y=0 ;;
          up) x=0; y=$((0 - external_height)) ;;
          down) x=0; y=$edp_height ;;
        esac

        exec ${swaymsg} output "$active_external" pos "$x" "$y"
        ;;
      *)
        usage
        ;;
    esac
  '';
  toggle-local-display = pkgs.writeShellScript "toggle-local-display" ''
    if ${swaymsg} -t get_outputs | ${pkgs.jq}/bin/jq -e \
      '.[] | select(.name == "eDP-1") | .active' >/dev/null; then
      ${swaymsg} output eDP-1 disable
    else
      ${swaymsg} output eDP-1 enable
    fi
  '';
in
{
  home.packages = [ swaymon ];

  wayland.windowManager.sway.config = {
    keybindings = {
      "Mod4+Ctrl+m" = "exec ${swaymon}/bin/swaymon external dup";
      "Mod4+Ctrl+d" = "exec ${toggle-local-display}";
    };
  };
}
