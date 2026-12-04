{ ... }:
{
  flake.modules.nixos.dolphin = {
    services.gvfs.enable = true;
  };

  flake.modules.homeManager.dolphin =
    { lib, pkgs, ... }:
    {
      home.packages = [ pkgs.kdePackages.dolphin ];

      # Outside Plasma nothing provides applications.menu, so KService builds
      # its app database (ksycoca) empty and Dolphin can't open any file.
      xdg.configFile."menus/applications.menu".source =
        "${pkgs.kdePackages.plasma-workspace}/etc/xdg/menus/plasma-applications.menu";

      home.activation.kbuildsycoca = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        run ${pkgs.kdePackages.kservice}/bin/kbuildsycoca6 --noincremental >/dev/null 2>&1 || true
      '';
    };
}
