# Steam, for Path of Exile 2 and other Proton games.
#
# Games opt into GameMode per title with the launch option
# `gamemoderun %command%`. GE-Proton is offered next to Valve's Proton
# builds as a fallback when a game misbehaves on them.
{
  flake.modules.nixos.steam =
    { pkgs, ... }:
    {
      unfreePackages = [
        "steam"
        "steam-unwrapped"
      ];

      programs.steam = {
        enable = true;
        # Proton's native Wayland driver instead of XWayland. A game that
        # misbehaves under it can opt out with the launch option
        # `PROTON_ENABLE_WAYLAND=0 %command%`.
        package = pkgs.steam.override { extraEnv.PROTON_ENABLE_WAYLAND = "1"; };
        extraCompatPackages = [ pkgs.proton-ge-bin ];
      };

      programs.gamemode = {
        enable = true;
        # GameMode can't leave the CPU governor alone: an empty setting means
        # "performance", which under amd-pstate-epp pins the energy preference
        # to performance and overrides power-profiles-daemon. "powersave" is
        # the governor power-profiles-daemon already runs, and switching to it
        # keeps the energy preference that the chosen profile set.
        settings.general = {
          desiredgov = "powersave";
          igpu_desiredgov = "powersave";
        };
      };
    };
}
