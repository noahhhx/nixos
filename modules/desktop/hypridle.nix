let
  # Hyprland 0.55 parses `hyprctl dispatch` arguments as Lua.
  dpmsOn = "hyprctl dispatch 'hl.dsp.dpms({ action = \"enable\" })'";
  dpmsOff = "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'";
in
{
  flake.modules.homeManager.hypridle =
    { pkgs, ... }:
    let
      # A sleep inhibitor, such as the one pi holds while an agent runs, makes
      # `systemctl suspend` fail. Retry until it clears instead of giving up
      # for the rest of the idle period. on-resume stops the loop.
      idleSuspend = pkgs.writeShellScript "idle-suspend" ''
        until systemctl suspend --no-ask-password 2>/dev/null; do sleep 30; done
      '';
    in
    {
      services.hypridle = {
        enable = true;
        settings = {
          general = {
            lock_cmd = "pidof hyprlock || hyprlock";
            # lock-session runs lock_cmd without blocking. hyprlock blocks until
            # unlock, so a command chained after it runs after the user logs in.
            before_sleep_cmd = "loginctl lock-session";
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
              on-timeout = "systemd-run --user --collect --unit=idle-suspend ${idleSuspend}";
              on-resume = "systemctl --user stop idle-suspend.service";
            }
          ];
        };
      };
    };
}
