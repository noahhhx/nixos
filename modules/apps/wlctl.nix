{ inputs, ... }:
{
  flake.modules.homeManager.wlctl =
    { pkgs, ... }:
    {
      home.packages = [ inputs.wlctl.packages.${pkgs.stdenv.hostPlatform.system}.default ];
    };
}
