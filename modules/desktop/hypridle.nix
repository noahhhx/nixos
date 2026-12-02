let
  # Hyprland 0.55 parses `hyprctl dispatch` arguments as Lua.
  dpmsOn = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
  dpmsOff = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
in
{
  flake.modules.homeManager.hypridle = {
    services.hypridle = {
      enable = true;
      settings = {
        general = {
          lock_cmd = "pidof hyprlock || hyprlock";
          before_sleep_cmd = "pidof hyprlock || hyprlock; ${dpmsOff}";
          after_sleep_cmd = dpmsOn;
        };

        listener = [
          {
            timeout = 300;
            on-timeout = "pidof hyprlock || hyprlock";
          }
          {
            timeout = 330;
            on-timeout = dpmsOff;
            on-resume = dpmsOn;
          }
          {
            timeout = 1800;
            on-timeout = "systemctl suspend";
          }
        ];
      };
    };
  };
}
