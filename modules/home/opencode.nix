{
  flake,
  args,
  pkgs,
  ...
}:
let
  opencodeDirPlugin = flake.packages.${args.arch}."opencode-dir";
in
{
  home.packages = [ pkgs.opencode ];

  home.file.".config/opencode/node_modules/opencode-dir".source =
    "${opencodeDirPlugin}/lib/node_modules/opencode-dir";

  home.file.".config/opencode/opencode.json".text = builtins.toJSON {
    "$schema" = "https://opencode.ai/config.json";
    permission = {
      external_directory = {
        "/nix/**" = "allow";
        "/tmp/**" = "allow";
        "~/.config/**" = "deny";
        "~/.local/**" = "deny";
      };
      read = {
        "/nix/**" = "allow";
        "/tmp/**" = "allow";
        "~/.config/**" = "deny";
        "~/.local/**" = "deny";
      };
      edit = {
        "/nix/**" = "deny";
        "/tmp/**" = "allow";
        "~/.config/**" = "deny";
        "~/.local/**" = "deny";
      };
    };
  };
}
