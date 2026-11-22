{ ... }:
let
  operator = "noah";
in
{
  flake.modules.nixos.tailscale = {
    services.tailscale = {
      enable = true;
      extraSetFlags = [ "--operator=${operator}" ];
    };

    networking.firewall.trustedInterfaces = [ "tailscale0" ];
  };

  flake.modules.homeManager.tailscale =
    { config, pkgs, ... }:
    {
      services.trayscale = {
        enable = true;
        package = pkgs.callPackage ./_trayscale.nix { };
      };
      home.packages = [ config.services.trayscale.package ];
    };
}
