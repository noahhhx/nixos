# Steam, for Path of Exile 2 and other Proton games.
#
# Games opt into GameMode per title with the launch option
# `gamemoderun %command%`. GE-Proton is offered next to Valve's Proton
# builds as a fallback when a game misbehaves on them.
{
  flake.modules.nixos.steam =
    { config, pkgs, ... }:
    let
      powerprofilesctl = "${config.services.power-profiles-daemon.package}/bin/powerprofilesctl";
      saved = "\${XDG_RUNTIME_DIR:-/tmp}/gamemode-power-profile";
    in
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
        # A game switches power-profiles-daemon to performance, which raises
        # the APU's power limits as well as the CPU's energy preference, and
        # the profile from before comes back when the last game exits.
        # GameMode's own governor switch would fight power-profiles-daemon, so
        # it stays on "powersave", the governor power-profiles-daemon runs.
        settings = {
          general = {
            desiredgov = "powersave";
            igpu_desiredgov = "powersave";
          };
          custom = {
            start = toString (
              pkgs.writeShellScript "gamemode-power-start" ''
                ${powerprofilesctl} get >"${saved}"
                ${powerprofilesctl} set performance
              ''
            );
            end = toString (
              pkgs.writeShellScript "gamemode-power-end" ''
                ${powerprofilesctl} set "$(cat "${saved}")"
                rm -f "${saved}"
              ''
            );
          };
        };
      };
    };
}
