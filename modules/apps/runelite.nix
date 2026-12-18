# Old School RuneScape through RuneLite, with Bolt for the Jagex account login.
#
# RuneLite on its own can't log in to a Jagex account. Bolt does the login
# and starts RuneLite with the session in JX_* variables. By default Bolt
# downloads RuneLite's launcher JAR and runs it with its own Java. Here Bolt
# runs the RuneLite from nixpkgs instead, through its "RuneLite launch
# command" setting. That launcher still downloads the matching client on each
# start, as the game's weekly updates require.
#
# Bolt keeps the setting in launcher.json, which it rewrites, so the wrapper
# sets it before every start. Bolt replaces a launcher.json that lacks any of
# its required keys with its defaults, so a missing file gets Bolt 0.24.0's
# defaults rather than just the one key. If a later Bolt resets that seed,
# the next start sets the command again.
#
# RuneLite draws through XWayland, which Hyprland leaves unscaled
# (force_zero_scaling), so it sets its own Java 2D scale. On Linux Java only
# takes whole scales and truncates the rest, so 1.67 would draw at 1x. The
# command rounds the focused monitor's scale instead: 2x on the laptop, 1x
# on the external monitor. The scale holds until RuneLite restarts.
{
  flake.modules.homeManager.runelite =
    { osConfig, pkgs, ... }:
    let
      runelite = pkgs.writeShellApplication {
        name = "runelite-scaled";
        runtimeInputs = [
          osConfig.programs.hyprland.package
          pkgs.gawk
          pkgs.jq
        ];
        text = ''
          scale=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused) | .scale' |
            awk '{ s = int($1 + 0.5); print (s < 1 ? 1 : s) }') || true
          exec ${pkgs.runelite}/bin/runelite --scale "''${scale:-1}" "$@"
        '';
      };

      defaults = pkgs.writeText "bolt-launcher.json" (
        builtins.toJSON {
          use_dark_theme = true;
          rs_plugin_loader = false;
          close_after_launch = false;
          check_announcements = true;
          fetch_rss_feeds = true;
          flatpak_rich_presence = false;
          runelite_use_custom_jar = false;
          use_custom_rs_config_uri = false;
          discard_expired_sessions = true;
          rs_launch_command = null;
          osrs_launch_command = null;
          runelite_custom_jar = null;
          hdos_launch_command = null;
          selected = {
            game = "osrs";
            client = "RuneLite";
            user_id = null;
          };
          userDetails = { };
        }
      );

      wrapper = pkgs.writeShellApplication {
        name = "bolt-launcher";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          config="''${XDG_CONFIG_HOME:-$HOME/.config}/bolt-launcher/launcher.json"
          mkdir -p "$(dirname "$config")"
          [[ -s $config ]] || install -m 644 ${defaults} "$config"
          # Bolt runs the command with execv, so it needs an absolute path.
          if updated=$(jq --arg command ${runelite}/bin/runelite-scaled \
            '.runelite_launch_command = $command | .runelite_use_custom_jar = false' "$config"); then
            printf '%s\n' "$updated" >"$config"
          fi
          exec ${pkgs.bolt-launcher}/bin/bolt-launcher "$@"
        '';
      };
    in
    {
      # The wrapper comes first, so it shadows Bolt's own bin/bolt-launcher,
      # which Bolt's desktop entry starts through PATH.
      home.packages = [
        (pkgs.symlinkJoin {
          name = "bolt-launcher-with-runelite";
          paths = [
            wrapper
            pkgs.bolt-launcher
          ];
        })
      ];
    };
}
