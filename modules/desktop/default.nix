{ config, ... }:
let
  inherit (config.flake.modules) nixos homeManager;
in
{
  flake.modules.nixos.desktop = {
    imports = with nixos; [
      base
      dolphin
      editors
      fonts
      herdr
      home-manager
      hyprland
      hyprlock
      keyring
      regreet
      user
      devenv
      intellij
      zsh
      zed
    ];
  };

  flake.modules.homeManager.desktop = {
    imports = with homeManager; [
      home
      hyprland
      hypridle
      hyprlock
      hyprpaper
      hyprpolkitagent
      hyprshot
      mako
      powr
      swayosd
      walker
      waybar
      kitty
      theme
      cursor
      git
      gh
      zed
      intellij
      pi
      devenv
      librewolf
      dolphin
      archive
      editors
      fastfetch
      btop
      moonlight
      bluetui
      wlctl
      wiremix
      ssh
      github-desktop
      lazydocker
      lazygit
      herdr
      vesktop
      vlc
      gwenview
    ];
  };
}
