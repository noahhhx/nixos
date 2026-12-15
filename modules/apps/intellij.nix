{
  flake.modules.nixos.intellij = {
    unfreePackages = [ "intellij-idea" ];
  };

  flake.modules.homeManager.intellij =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.intellij-idea ];
    };
}
