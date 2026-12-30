# Derived from https://github.com/jvanbruegge/nix-config/tree/master/sway
{
  flake,
  config,
  args,
  pkgs,
  lib,
  ...
}:
let
  inherit (lib) foldl';
  inherit (pkgs) writeShellScriptBin;
  inherit (config.home) defaults;
  swaylock = "${pkgs.swaylock}/bin/swaylock";
  pamixer = "${pkgs.pamixer}/bin/pamixer";
  brightnessctl = "${pkgs.brightnessctl}/bin/brightnessctl";
  playerctl = "${pkgs.playerctl}/bin/playerctl";
  batsignal = "${pkgs.batsignal}/bin/batsignal";
  udiskie-umount = "${pkgs.udiskie}/bin/udiskie-umount";
  bitwarden-menu = writeShellScriptBin "bitwarden-menu-wofi" ''
    config="$HOME/.config/bwm/config.ini"
    ${pkgs.coreutils}/bin/mkdir -p "$(${pkgs.coreutils}/bin/dirname "$config")"

    if [ ! -f "$config" ]; then
      ${pkgs.coreutils}/bin/cat >"$config" <<'EOF'
[dmenu]
dmenu_command = wofi
EOF
    else
      ${pkgs.gnused}/bin/sed -i \
        '/^\[dmenu\]/,/^\[/ s/^dmenu_command[[:space:]]*=.*/dmenu_command = wofi/' \
        "$config"
    fi

    exec ${lib.getExe pkgs.bitwarden-menu} "$@"
  '';
  menu = "${defaults.launcher} -S run";
  swaymsg = "${pkgs.sway}/bin/swaymsg";
  primaryDisplay = args.primaryDisplay or null;
  primaryDisplayName = if primaryDisplay == null then "" else primaryDisplay;

  rename-workspace = writeShellScriptBin "rename-workspace" ''
    name=''$(${defaults.launcher} -d </dev/null)
    ${swaymsg} rename workspace to \$name
  '';

  change-workspace = writeShellScriptBin "change-workspace" ''
    workspace=''$(${swaymsg} -t get_workspaces | ${pkgs.jq}/bin/jq '.[].name' | ${pkgs.coreutils}/bin/tr -d '"' | ${defaults.launcher} -d)
    ${swaymsg} workspace ''${workspace}
  '';

  swaymon = writeShellScriptBin "swaymon" ''
    set -eu
    primary_display="${primaryDisplayName}"

    usage() {
      printf '%s\n' \
        'usage: swaymon external {right|left|up|down|enable|disable|dup}' >&2
      exit 2
    }

    outputs="$(${swaymsg} -t get_outputs)"
    active_external="$(${pkgs.jq}/bin/jq -r --arg primary "$primary_display" '
      first(.[] | select(.active and .name != $primary) | .name) // empty
    ' <<< "$outputs")"
    any_external="$(${pkgs.jq}/bin/jq -r --arg primary "$primary_display" '
      first(.[] | select(.active and .name != $primary) | .name)
      // first(.[] | select(.name != $primary) | .name)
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
          exec ${swaymsg} focus output "$primary_display"
        fi
        [ -n "$active_external" ] || {
          printf '%s\n' 'No active external output found.' >&2
          exit 1
        }
        ${pkgs.jq}/bin/jq -r --arg output "$active_external" \
          '.[] | select(.output == $output) | .name' \
          <<< "$(${swaymsg} -t get_workspaces)" > "$state_file"
        move_workspaces "$primary_display"
        ${pkgs.coreutils}/bin/nohup ${pkgs.wl-mirror}/bin/wl-mirror \
          --fullscreen-output "$active_external" "$primary_display" >/dev/null 2>&1 &
        ${pkgs.coreutils}/bin/sleep 0.2
        exec ${swaymsg} focus output "$primary_display"
        ;;
      right|left|up|down)
        [ -n "$active_external" ] || {
          printf '%s\n' 'No active external output found.' >&2
          exit 1
        }
        read -r primary_width primary_height external_width external_height <<< "$(${pkgs.jq}/bin/jq -r --arg primary "$primary_display" --arg external "$active_external" '
          (first(.[] | select(.name == $primary) | .rect) // {}) as $primary_rect
          | (first(.[] | select(.name == $external) | .rect) // {}) as $external_rect
          | [$primary_rect.width, $primary_rect.height, $external_rect.width, $external_rect.height]
          | @tsv
        ' <<< "$outputs")"

        ${swaymsg} output "$primary_display" pos 0 0
        case "$action" in
          right) x=$primary_width; y=0 ;;
          left) x=$((0 - external_width)); y=0 ;;
          up) x=0; y=$((0 - external_height)) ;;
          down) x=0; y=$primary_height ;;
        esac

        exec ${swaymsg} output "$active_external" pos "$x" "$y"
        ;;
      *)
        usage
        ;;
    esac
  '';
  toggle-local-display = pkgs.writeShellScript "toggle-local-display" ''
    primary_display="${primaryDisplayName}"
    if ${swaymsg} -t get_outputs | ${pkgs.jq}/bin/jq -e --arg primary "$primary_display" \
      '.[] | select(.name == $primary) | .active' >/dev/null; then
      ${swaymsg} output "$primary_display" disable
    else
      ${swaymsg} output "$primary_display" enable
    fi
  '';

  mergeAttrs = foldl' (a: b: a // b) { };
  numerals = [
    "0"
    "1"
    "2"
    "3"
    "4"
    "5"
    "6"
    "7"
    "8"
    "9"
  ];
  directions = [
    {
      dir = "left";
      vimkey = "h";
    }
    {
      dir = "down";
      vimkey = "j";
    }
    {
      dir = "up";
      vimkey = "k";
    }
    {
      dir = "right";
      vimkey = "l";
    }
  ];
  alt = "Mod1";
  super = "Mod4";
  forEachDirection = (
    {
      dir,
      vimkey,
      ...
    }:
    {
      "${super}+${dir}" = "focus ${dir}";
      "${super}+${vimkey}" = "focus ${dir}";
      "${super}+Shift+${dir}" = "move ${dir}";
      "${super}+Shift+${vimkey}" = "move ${dir}";
    }
  );
  forEachNum = (
    num: {
      "${super}+${num}" = "workspace \"${num}\"";
      "${super}+Shift+${num}" = "move container to workspace \"${num}\"; workspace \"${num}\"";
    }
  );
  numericBindings = mergeAttrs (map forEachNum numerals);
  dirBindings = mergeAttrs (map forEachDirection directions);
in
{
  home.packages = [
    pkgs.grim
    pkgs.slurp
    pkgs.wl-clipboard
    pkgs.wl-mirror
    pkgs.wofi
    pkgs.pamixer
    pkgs.swaylock
    pkgs.brightnessctl
    pkgs.batsignal
  ];

  # Notify on low battery
  systemd.user.services.batsignal = {
    Install.WantedBy = [ "graphical-session.target" ];
    Unit = {
      Description = "Battery status daemon";
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      Type = "simple";
      ExecStart = batsignal;
  };
};

  programs.swaylock = {
    enable = true;
    settings = {
      show-failed-attempts = true;
    };
  };

  services.dunst = {
    enable = true;
  };

  services.kanshi = {
    enable = true;
    systemdTarget = "sway-session.target";
  };

  wayland.systemd.target = "sway-session.target";

  wayland.windowManager.sway = {
    enable = true;
    checkConfig = false;
    wrapperFeatures = {
      gtk = true;
      base = true;
    };
    systemd.enable = true;

    config = {
      bars = [ ];
      modifier = super;

      window.border = 0;
      floating.border = 0;

      terminal = lib.getExe config.programs.kitty.package;
      inherit menu;

      input = with config.home.kbLayout; {
        "*" = {
          xkb_layout = layout;
          # FIXME: An empty variant is rejected by sway.
          #xkb_variant = variant;
          xkb_options = options;
          tap = "disabled";
        };
      };

      output."*".bg = "${flake + "/files/wallpaper.png"} fit";

      keybindings =
        numericBindings
        // dirBindings
        // {
          # System controls
          "${super}+Ctrl+F2" = "exec ${change-workspace}";
          "${super}+Ctrl+Shift+F2" = "exec ${rename-workspace}";
          "${super}+Ctrl+F4" = "exit";
          "${super}+Ctrl+F5" = "reload";
          "${super}+Ctrl+F6" = "exec sudo systemctl suspend";
          "${super}+Ctrl+F7" = "exec sudo systemctl poweroff";

          # Launch
          "${super}+Shift+t" = "exec ${defaults.terminal}";
          "${super}+Shift+f" = "exec ${defaults.browser}";
          "${super}+Shift+e" = "exec ${defaults.fileManager}";
          "${super}+Shift+w" = "exec ${defaults.emailProgram}";
          "${super}+Shift+u" = "exec ${udiskie-umount} -a";
          "${super}+Shift+b" = "exec ${bitwarden-menu}/bin/bitwarden-menu-wofi";
           "${super}+r" = "exec ${menu}";

          # App specific
          "${super}+${alt}+Shift+v" = "floating toggle";
          "${super}+Shift+F11" = "fullscreen toggle";
          "${super}+Shift+${alt}+z" = "mode resize";
          "${super}+Shift+z" = "splith";
          "${super}+Shift+v" = "splitv";
          "${super}+Shift+${alt}+s" = "layout stacking";
          "${super}+Shift+g" = "layout tabbed";
          "${super}+Shift+${alt}+g" = "layout tabbed";
          "${super}+Shift+${alt}+e" = "layout toggle split";
          "${super}+${alt}+p" = "focus parent";

          "${super}+${alt}+f" = "focus mode_toggle";
          "${super}+Shift+${alt}+f" = "floating toggle";

          "${super}+${alt}+m" = "scratchpad show";
          "${super}+Shift+${alt}+m" = "move to scratchpad";

          # Kill
          "${super}+F4" = "kill";
          "${super}+${alt}+F4" = "kill";
          "${alt}+F4" = "kill";

          # Lock screen
          "${super}+Shift+Return" = "exec ${swaylock}";

          # Screen mirror (untested)
          #"${super}+Shift+p" = "exec wl-mirror $(slurp -o -f '%o')";

          # Move workspaces to other monitors
          "${super}+bracketleft" = "focus output left";
          "${super}+bracketright" = "focus output right";
          "${super}+Shift+bracketleft" = "move workspace to output left";
          "${super}+Shift+bracketright" = "move workspace to output right";

          "${super}+o" = "workspace prev_on_output";
          "${super}+p" = "workspace next_on_output";
          "${super}+Shift+o" = "move container to workspace prev_on_output; workspace prev_on_output";
          "${super}+Shift+p" = "move container to workspace next_on_output; workspace next_on_output";

          # Screenshots
          "Print" = "exec grim -g \"$(slurp)\" - | wl-copy";
          "Shift+Print" =
            "exec mkdir -p ~/images && grim -g \"$(slurp)\" - >~/images/screenshot_$(date -Iseconds).png";

          # Volume control
          "XF86AudioRaiseVolume" = "exec ${pamixer} --increase 5";
          "XF86AudioLowerVolume" = "exec ${pamixer} --decrease 5";
          "XF86AudioMute" = "exec ${pamixer} --toggle-mute";
          "XF86AudioMicMute" = "exec ${pamixer} --toggle-mute --default-source";

          # Laptop brightness
          "XF86MonBrightnessUp" = "exec ${brightnessctl} set '+20%'";
          "XF86MonBrightnessDown" = "exec ${brightnessctl} set '20%-'";

          "XF86AudioPlay" = "exec ${playerctl} play-pause";
          "XF86AudioNext" = "exec ${playerctl} next";
          "XF86AudioPrev" = "exec ${playerctl} previous";
        };

    };
  };
}
// lib.mkIf (primaryDisplay != null) {
  home.packages = [ swaymon ];

  wayland.windowManager.sway.config.keybindings = {
    "Mod4+Ctrl+m" = "exec ${swaymon}/bin/swaymon external dup";
    "Mod4+Ctrl+d" = "exec ${toggle-local-display}";
  };
}
