{
  pkgs,
  args,
  ...
}:
{
  config = {
    home = {
      username = "cdo";
      fullName = "Christina O'Donnell";
      mainEmail = "cdo@mutix.org";

      defaults =
        if args.graphical then
          {
            shellPackage = pkgs.fish;
            shell = "${pkgs.fish}/bin/fish";
            editor = "${pkgs.neovim}/bin/nvim";
            browser = "${pkgs.brave}/bin/brave --profile-directory=\"Default\"";
            terminal = "${pkgs.kitty}/bin/kitty";
            desktop = "sway";
            launcher = "${pkgs.wofi}/bin/wofi";
            fileManager = "${pkgs.thunar}/bin/thunar";
            emailProgram = "${pkgs.thunderbird}/bin/thunderbird";
            passwordManager = "${pkgs.keepassxc}/bin/keepassxc";
            diffTool = "${pkgs.neovim}/bin/nvim -d";
            mergeTool = "${pkgs.neovim}/bin/nvim -d";
          }
        else
          {
            shellPackage = pkgs.fish;
            shell = "${pkgs.fish}/bin/fish";
            editor = "${pkgs.vim}/bin/vim";
          };

      kbLayout = {
        # Greek on altgr
        layout = "us,gr";
        variant = "";
        options = "grp:switch,caps:escape,compose:menu";
      };
    };
  };
}
