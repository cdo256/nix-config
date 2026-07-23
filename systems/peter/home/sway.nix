{
  wayland.windowManager.sway.config = {
    output = {
      "DP-3" = {
        mode = "3840x2160";
        pos = "0,0";
      };
      "DP-2" = {
        mode = "3840x2160";
        pos = "3840,0";
      };
    };
    input = {
      tablet_tool.map_to_output = "DP-2";
    };
  };
}
