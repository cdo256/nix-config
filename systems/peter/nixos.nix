{
  config,
  ...
}:
{
  config = {
    services = {
      dbus.implementation = "dbus";
      printing.enable = true;
      borgbase.enable = true;
    };
    fonts.fontconfig.subpixel.rgba = "rgb";
    fonts.fontconfig.subpixel.lcdfilter = "default";
  };
}
