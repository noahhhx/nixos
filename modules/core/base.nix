{ config, inputs, ... }:
let
  inherit (config.flake.modules) nixos;
in
{
  flake.modules.nixos.base =
    { config, lib, ... }:
    {
      imports = [ nixos.boot ];

      # Features add the unfree packages they need here. A list merges across
      # modules, while several allowUnfreePredicate definitions would clash.
      options.unfreePackages = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Names of unfree packages (lib.getName) that nixpkgs may evaluate.";
      };

      config = {
        nixpkgs.config.allowUnfreePredicate = pkg: builtins.elem (lib.getName pkg) config.unfreePackages;

        nix.settings = {
          experimental-features = [
            "nix-command"
            "flakes"
          ];
          auto-optimise-store = true;
        };

        nix.gc = {
          automatic = true;
          dates = "weekly";
          persistent = true;
          options = "--delete-older-than 14d";
        };

        nix.registry.nixpkgs.flake = inputs.nixpkgs;
        nix.nixPath = [ "nixpkgs=flake:nixpkgs" ];

        networking.firewall.enable = true;

        time.timeZone = "Europe/London";
      };
    };
}
