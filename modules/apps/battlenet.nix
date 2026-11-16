# Battle.net (and Hearthstone through it) on Proton via umu-launcher, which
# runs Proton inside Steam's runtime container without Steam itself.
#
# Nix can't hold the Wine prefix, the login or the game files, so the
# `battlenet` command creates them on first run: it builds the prefix,
# downloads Blizzard's installer and runs it. Later runs start the launcher.
{ inputs, ... }:
let
  launcher = "drive_c/Program Files (x86)/Battle.net/Battle.net Launcher.exe";
  installerUrl = "https://downloader.battle.net/download/getInstallerForGame?os=win&gameProgram=BATTLENET_APP&version=Live";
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

      battlenet = pkgs.writeShellApplication {
        name = "battlenet";
        runtimeInputs = with pkgs; [
          coreutils
          curl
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

          cache="''${XDG_CACHE_HOME:-$HOME/.cache}/battlenet"
          log="$cache/battlenet.log"
          mkdir -p "$cache"
          exec >>"$log" 2>&1
          echo "=== $(date) battlenet $*"

          if [[ -f "$launcher" ]]; then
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
      };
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
}
