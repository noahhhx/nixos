{ ... }:
let
  imageTypes = [
    "image/png"
    "image/jpeg"
    "image/gif"
    "image/webp"
    "image/bmp"
    "image/tiff"
    "image/svg+xml"
    "image/avif"
    "image/heif"
    "image/x-icon"
  ];
in
{
  flake.modules.homeManager.gwenview =
    { lib, pkgs, ... }:
    {
      home.packages = [ pkgs.kdePackages.gwenview ];

      xdg.mimeApps = {
        enable = true;
        defaultApplications = lib.genAttrs imageTypes (_: "org.kde.gwenview.desktop");
      };
    };
}
