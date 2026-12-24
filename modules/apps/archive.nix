{ ... }:
{
  flake.modules.homeManager.archive =
    { pkgs, ... }:
    {
      home.packages = with pkgs; [
        kdePackages.ark # ships the Dolphin extract/compress context-menu plugins
        _7zz # unzip cannot open AES-encrypted zips; 7zz can
        zip
        unzip
      ];
    };
}
