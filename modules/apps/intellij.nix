{
  flake.modules.nixos.intellij = {
    unfreePackages = [ "idea" ];
  };

  flake.modules.homeManager.intellij =
    { pkgs, ... }:
    {
      home.packages = [ pkgs.jetbrains.idea ];
    };
}
