# Battle.net (and Hearthstone through it) on Proton via umu-launcher, which
# runs Proton inside Steam's runtime container without Steam itself.
#
# Nix can't hold the Wine prefix, the login or the game files, so the
# `battlenet` command creates them on first run: it builds the prefix,
# downloads Blizzard's installer and runs it. Later runs start the launcher.
#
# The hearthstone-deck-tracker aspect adds `hdt`, HearthSim's tracker and
# HSReplay.net uploader. It must share Hearthstone's prefix and wineserver to
# see the game, so on first run it installs .NET 4.8 and HDT into the same
# prefix. Later runs join the running Battle.net container.
{ inputs, ... }:
let
  launcher = "drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe";
  installerUrl = "https://downloader.battle.net/download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live";
  hdtExe = "drive_c/users/steamuser/AppData/Local/HearthstoneDeckTracker/HearthstoneDeckTracker.exe";
  hdtConfig = "drive_c/users/steamuser/AppData/Roaming/HearthstoneDeckTracker/config.xml";
  hdtInstallerUrl = "https://github.com/HearthSim/HDT-Releases/releases/latest/download/HDT-Installer.exe";

  # `battlenet` and `hdt` share one prefix, Proton and umu setup, so they can
  # run in one container.
  mkLauncher =
    pkgs: name: text:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = with pkgs; [
        coreutils
        curl
        gnugrep
        gnused
        procps
        systemd
        util-linux
        libnotify
        inputs.umu.packages.${pkgs.stdenv.hostPlatform.system}.umu-launcher
      ];
      text = ''
        prefix="''${BATTLENET_PREFIX:-$HOME/Games/battlenet}"
        launcher="$prefix/${launcher}"

        export WINEPREFIX="$prefix"
        export GAMEID=umu-battlenet
        # GE-Proton from nixpkgs, so the flake lock pins it. umu still
        # downloads the Steam runtime that this Proton build requires.
        export PROTONPATH="${pkgs.proton-ge-bin.steamcompattool}"
        # Fixes a blank Battle.net login window under Wine.
        export WINE_SIMULATE_WRITECOPY=1
        # Each umu launch gets its own container with its own wineserver.
        # This makes a launch expose its container and later launches join
        # it, so HDT can see Hearthstone. umu looks for a running container
        # for about five seconds before it starts a new one.
        export UMU_CONTAINER_NSENTER=1

        cache="''${XDG_CACHE_HOME:-$HOME/.cache}/battlenet"
        mkdir -p "$cache"

        # True while a wineserver serves this prefix, in any container.
        prefix_running() {
          local pid running
          for pid in $(pgrep -x wineserver || true); do
            running=$(tr '\0' '\n' <"/proc/$pid/environ" 2>/dev/null | sed -n 's/^WINEPREFIX=//p') || continue
            if [[ -n $running && $(realpath -m "$running") == "$(realpath -m "$prefix")" ]]; then
              return 0
            fi
          done
          return 1
        }

        # umu names a container's launcher service after the md5 of the prefix.
        container_bus="com.steampowered.App$(printf %s "$(realpath -m "$prefix")" | md5sum | cut -d' ' -f1)"
        container_shared() {
          busctl --user list --acquired --no-legend | cut -d' ' -f1 | grep -qxF "$container_bus"
        }

        # A second wineserver on the same prefix corrupts its registry. That
        # happens when the running session exposes no container to join.
        ensure_joinable() {
          if prefix_running && ! container_shared; then
            notify-send --urgency=critical "$1" "Battle.net is running in a session that can't be shared. Quit Battle.net and Hearthstone, then try again."
            exit 1
          fi
        }

        ${text}
      '';
    };
in
{
  flake.modules.nixos.battlenet = {
    # Battle.net needs the 32-bit graphics stack.
    hardware.graphics.enable32Bit = true;
    programs.gamemode.enable = true;
  };

  flake.modules.homeManager.battlenet =
    { pkgs, ... }:
    let
      # The official logo from Wikimedia Commons (CC BY-SA 4.0), cropped to
      # the emblem by replacing its viewBox. The original includes the wordmark.
      icon =
        pkgs.runCommand "battlenet-icon.svg"
          {
            src = pkgs.fetchurl {
              url = "https://upload.wikimedia.org/wikipedia/commons/a/a4/Battle.net_logo.svg";
              hash = "sha256-AKmDMZdQJh3a7N6/75NDxzyyE6sgLRVK3c6bEfAC2r0=";
            };
          }
          ''
            substitute $src $out --replace-fail \
              'width="1440" height="796" preserveAspectRatio="none" style="display:block" viewBox="0 0 2048 1132"' \
              'width="512" height="512" viewBox="574 -49.5 900 900"'
          '';

      battlenet = mkLauncher pkgs "battlenet" ''
        log="$cache/battlenet.log"
        exec >>"$log" 2>&1
        echo "=== $(date) battlenet $*"

        if [[ -f "$launcher" ]]; then
          ensure_joinable "Battle.net"
          exec umu-run "$launcher" "$@"
        fi

        # Only one first-run setup at a time. umu-run inherits the lock, so
        # it stays held until the installer exits.
        exec 9>"$cache/setup.lock"
        if ! flock -n 9; then
          notify-send "Battle.net" "Setup is still running. Progress is logged to $log"
          exit 0
        fi

        # Blizzard's installer can't resume a half-finished prefix, so move
        # it aside instead of reusing it.
        if [[ -d "$prefix" ]]; then
          mv "$prefix" "$prefix.partial-$(date +%Y%m%d-%H%M%S)"
        fi
        mkdir -p "$prefix"

        notify-send "Battle.net" "First run: downloading Proton and the installer. This can take a while."
        if ! curl --fail --location --retry 3 --output "$cache/Battle.net-Setup.exe" "${installerUrl}" ||
          ! PROTON_VERB=run umu-run "$cache/Battle.net-Setup.exe"; then
          notify-send --urgency=critical "Battle.net" "Setup failed. See $log"
          exit 1
        fi
      '';
    in
    {
      home.packages = [ battlenet ];

      xdg.desktopEntries.battlenet = {
        name = "Battle.net";
        comment = "Blizzard launcher for Hearthstone, run through Proton";
        exec = "battlenet";
        icon = "${icon}";
        categories = [ "Game" ];
        terminal = false;
      };
    };

  flake.modules.homeManager.hearthstone-deck-tracker =
    { pkgs, ... }:
    let
      # HDT's own icon, largest frame of the .ico, from a pinned commit.
      icon =
        pkgs.runCommand "hearthstone-deck-tracker.png"
          {
            src = pkgs.fetchurl {
              url = "https://raw.githubusercontent.com/HearthSim/Hearthstone-Deck-Tracker/2698623dc0e91491671a614ae176f9db68831aa7/Hearthstone%20Deck%20Tracker/Images/HearthstoneDeckTracker.ico";
              hash = "sha256-26Lsktq06763ubBWDZ+o55GHaCdMppqXj+DwAMTLIAs=";
            };
            nativeBuildInputs = [ pkgs.imagemagick ];
          }
          ''
            magick "$src[3]" $out
          '';

      # Seeds settings before HDT's first start, and HDT keeps them. Software
      # rendering avoids the black and flickering WPF windows that HDT shows
      # under DXVK.
      seedConfig = pkgs.writeText "hdt-config.xml" ''
        <?xml version="1.0" encoding="utf-8"?>
        <Config>
          <HearthstoneDirectory>C:\Program Files (x86)\Hearthstone</HearthstoneDirectory>
          <UseHardwareAcceleration>false</UseHardwareAcceleration>
          <StartWithWindows>false</StartWithWindows>
        </Config>
      '';

      hdt = mkLauncher pkgs "hdt" ''
        hdt="$prefix/${hdtExe}"
        log="$cache/hdt.log"
        exec >>"$log" 2>&1
        echo "=== $(date) hdt $*"

        if [[ ! -f "$launcher" ]]; then
          notify-send "Hearthstone Deck Tracker" "Install Battle.net and Hearthstone first: start Battle.net from the menu."
          exit 1
        fi

        # HDT usually joins a running session, so don't wait for it to end.
        export PROTON_VERB=run

        if [[ -f "$hdt" ]]; then
          ensure_joinable "Hearthstone Deck Tracker"
          exec umu-run "$hdt" "$@"
        fi

        exec 9>"$cache/hdt-setup.lock"
        if ! flock -n 9; then
          notify-send "Hearthstone Deck Tracker" "Setup is still running. Progress is logged to $log"
          exit 0
        fi

        # winetricks replaces Wine Mono and restarts the wineserver, so it
        # needs the prefix to itself.
        if prefix_running; then
          notify-send "Hearthstone Deck Tracker" "Quit Battle.net and Hearthstone first. Setup installs .NET into their prefix."
          exit 1
        fi

        fail() {
          notify-send --urgency=critical "Hearthstone Deck Tracker" "Setup failed. See $log"
          exit 1
        }

        notify-send "Hearthstone Deck Tracker" "First run: installing .NET Framework 4.8, then HDT. This takes several minutes."

        if ! grep -qx dotnet48 "$prefix/winetricks.log" 2>/dev/null; then
          # dotnet48 leaves the prefix on Windows 7. Restore the version
          # Hearthstone ran on.
          winver=win10
          if grep -q '^"CurrentBuild"="2[2-9][0-9][0-9][0-9]"' "$prefix/system.reg"; then
            winver=win11
          fi
          # winetricks can exit non-zero on harmless warnings, and logs a
          # verb only after it installs, so trust the log.
          umu-run winetricks dotnet48 || true
          grep -qx dotnet48 "$prefix/winetricks.log" 2>/dev/null || fail
          umu-run winetricks "$winver" || fail
        fi

        config="$prefix/${hdtConfig}"
        if [[ ! -f "$config" ]]; then
          mkdir -p "$(dirname "$config")"
          install -m 644 ${seedConfig} "$config"
        fi

        # The official installer. HDT updates itself from then on, and the
        # installer starts it when it finishes.
        if ! curl --fail --location --retry 3 --output "$cache/HDT-Installer.exe" "${hdtInstallerUrl}" ||
          ! umu-run "$cache/HDT-Installer.exe"; then
          fail
        fi
      '';
    in
    {
      home.packages = [ hdt ];

      xdg.desktopEntries.hearthstone-deck-tracker = {
        name = "Hearthstone Deck Tracker";
        comment = "Hearthstone deck tracker and HSReplay.net uploader, run through Proton";
        exec = "hdt";
        icon = "${icon}";
        categories = [ "Game" ];
        terminal = false;
      };
    };
}
