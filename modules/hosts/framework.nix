{ config, inputs, ... }:
let
  inherit (config.flake.modules) nixos homeManager;
in
{
  hosts.framework = {
    imports = [
      nixos.desktop
      nixos.audio
      nixos.framework
      nixos.tailscale
      nixos.mullvad
      nixos.docker
      nixos.secrets
      nixos.eoscam
      nixos.obs
      nixos.pi-usb-link
      nixos.bounce
      nixos.battlenet
      nixos.steam
      ./_facts/framework.nix
    ];

    home-manager.users.noah = {
      home.stateVersion = "26.05";
      imports = [
        homeManager.desktop
        homeManager.tailscale
        homeManager.battlenet
        homeManager.hearthstone-deck-tracker
        homeManager.runelite
      ];
      runelite.sideloadedPlugins =
        with inputs.tool-leprechaun.packages.x86_64-linux;
        [
          familiar
          character-info
          zulrah
          aoe-warnings
          inferno
          alchemical-hydra
        ]
        ++ [ inputs.self.packages.x86_64-linux.mobcheck ];
    };

    networking.hostName = "framework";
    nixpkgs.hostPlatform = "x86_64-linux";
    system.stateVersion = "26.05";
  };
}
