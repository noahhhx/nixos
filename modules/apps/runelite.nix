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
#
# runelite.sideloadedPlugins loads plugin packages that aren't on the Plugin
# Hub, such as those from the tool-leprechaun flake. Each package holds its
# JARs in share/runelite/sideloaded-plugins. RuneLite loads them from
# ~/.runelite/sideloaded-plugins only in developer mode, and it refuses
# developer mode whenever the launcher started the client. So with any
# plugins set, the command runs the launcher only to update the client: in
# its JVM launch mode it downloads and verifies the client, then starts it
# with RUNELITE_VMARGS appended to the java command, and -version makes that
# java exit instead. The command then starts those client JARs itself, with
# -ea and --developer-mode. Neither the launch mode nor RUNELITE_VMARGS is
# saved to the launcher's settings.
#
# Bolt sets HOME to its own data directory, but Java reads user.home from
# passwd, so RuneLite's files stay under the real home directory.
{
  flake.modules.homeManager.runelite =
    {
      config,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      plugins = config.runelite.sideloadedPlugins;
      runeliteDir = "${config.home.homeDirectory}/.runelite";

      launch =
        if plugins == [ ] then
          ''exec ${pkgs.runelite}/bin/runelite --scale "''${scale:-1}" "$@"''
        else
          ''
            RUNELITE_VMARGS=-version ${pkgs.runelite}/bin/runelite --launch-mode=JVM >/dev/null ||
              echo "RuneLite launcher failed to update the client; starting the last one it downloaded." >&2
            shopt -s nullglob
            jars=(${runeliteDir}/repository2/*.jar)
            if ((''${#jars[@]} == 0)); then
              echo "No RuneLite client in ${runeliteDir}/repository2." >&2
              exit 1
            fi
            export LD_LIBRARY_PATH=${
              lib.makeLibraryPath [
                pkgs.libGL
                pkgs.libxxf86vm
              ]
            }''${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
            # The JVM options are the launcher's own.
            exec ${pkgs.jre}/bin/java -ea -cp "$(IFS=:; echo "''${jars[*]}")" \
              -Xmx768m -Xss2m -XX:CompileThreshold=1500 \
              --add-opens=java.base/java.net=ALL-UNNAMED --add-opens=java.base/java.io=ALL-UNNAMED \
              -Dsun.java2d.uiScale="''${scale:-1}" -Dsun.java2d.opengl=false \
              net.runelite.client.RuneLite --developer-mode "$@"
          '';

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
          ${launch}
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
      options.runelite.sideloadedPlugins = lib.mkOption {
        type = lib.types.listOf lib.types.package;
        default = [ ];
        description = "Packages whose share/runelite/sideloaded-plugins JARs RuneLite side-loads in developer mode.";
      };

      config.home.file.".runelite/sideloaded-plugins" = lib.mkIf (plugins != [ ]) {
        source = pkgs.symlinkJoin {
          name = "runelite-sideloaded-plugins";
          paths = plugins;
          stripPrefix = "/share/runelite/sideloaded-plugins";
        };
        recursive = true;
      };

      # The wrapper comes first, so it shadows Bolt's own bin/bolt-launcher,
      # which Bolt's desktop entry starts through PATH.
      config.home.packages = [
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
