{ ... }:
{
  flake.modules.homeManager.waybar =
    { pkgs, ... }:
    {
      programs.waybar = {
        enable = true;
        systemd.enable = true;
      };

      home.packages = [
        (pkgs.writeShellApplication {
          name = "waybar-calendar";
          text = builtins.readFile ./waybar/calendar.sh;
        })
        (pkgs.writeShellApplication {
          name = "waybar-power-profile";
          runtimeInputs = [
            pkgs.power-profiles-daemon
            pkgs.gnused
            pkgs.gnugrep
            pkgs.gawk
            pkgs.coreutils
          ];
          text = builtins.readFile ./waybar/power-profile.sh;
        })
      ];

      xdg.configFile = {
        "waybar/config.jsonc".source = ./waybar/config.jsonc;
        "waybar/style.css".source = ./waybar/style.css;
      };
    };
}
