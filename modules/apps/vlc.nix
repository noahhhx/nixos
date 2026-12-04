{ ... }:
let
  videoTypes = [
    "video/mp4"
    "video/x-matroska"
    "video/webm"
    "video/quicktime"
    "video/x-msvideo"
    "video/mpeg"
    "video/ogg"
    "video/x-flv"
    "video/3gpp"
  ];
in
{
  flake.modules.homeManager.vlc =
    { lib, pkgs, ... }:
    {
      home.packages = [ pkgs.vlc ];

      xdg.mimeApps = {
        enable = true;
        defaultApplications = lib.genAttrs videoTypes (_: "vlc.desktop");
      };
    };
}
