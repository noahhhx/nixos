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
  # HDT installs with Velopack, which keeps the running version in current/
  # and swaps it in place on update.
  hdtExe = "drive_c/users/steamuser/AppData/Local/HearthstoneDeckTracker/current/HearthstoneDeckTracker.exe";
  hdtConfig = "drive_c/users/steamuser/AppData/Roaming/HearthstoneDeckTracker/config.xml";
  hdtInstallerUrl = "https://github.com/HearthSim/HDT-Releases/releases/latest/download/HDT-Installer.exe";

  # GE-Proton with Wine's per-device mouse button map turned off. On every
  # XInput2 slave switch, which XWayland sends constantly as the pointer moves
  # between its absolute and relative devices, Wine's update_device_mapping
  # (winex11.drv/mouse.c) opens the new source device and reads its button map
  # with no X error trap. XOpenDevice also finds disabled devices but
  # XGetDeviceButtonMapping doesn't, so a device that XWayland just disabled
  # gets XI_BadDevice, and Xlib's default handler exits the process. That
  # closed HDT at the end of games. Upstream Wine has the same code. Wine then
  # uses only the core pointer map, which XWayland's devices all share.
  #
  # The function is patched to return at once. Wine resolves the real path of
  # its binaries and ntdll.so to find winex11.so, so bin/ and the unix
  # libraries are copied and the rest of the tree is linked.
  protonFor =
    pkgs:
    pkgs.runCommand "proton-ge-xwayland-fix" { nativeBuildInputs = [ pkgs.binutils ]; } ''
      src=${pkgs.proton-ge-bin.steamcompattool}
      link_except() {
        local from=$1 to=$2 entry
        shift 2
        mkdir -p "$to"
        for entry in "$from"/*; do
          [[ " $* " == *" ''${entry##*/} "* ]] || ln -s "$entry" "$to/"
        done
      }
      link_except "$src" "$out" files
      link_except "$src/files" "$out/files" bin lib
      link_except "$src/files/lib" "$out/files/lib" wine
      link_except "$src/files/lib/wine" "$out/files/lib/wine" x86_64-unix i386-unix
      cp -a "$src/files/bin" "$out/files/bin"
      for arch in x86_64 i386; do
        cp -a "$src/files/lib/wine/$arch-unix" "$out/files/lib/wine/$arch-unix"
        so="$out/files/lib/wine/$arch-unix/winex11.so"
        chmod u+w "$so"
        addr=$(nm "$so" | awk '$3 == "update_device_mapping" { print $1 }')
        if [[ -z $addr ]]; then
          echo "update_device_mapping not found in $so" >&2
          exit 1
        fi
        # The file offset of the address, from the executable LOAD segment.
        offset=$(readelf -lW "$so" | awk -v addr=$((16#$addr)) '
          $1 == "LOAD" && / R E / {
            off = strtonum($2); vaddr = strtonum($3); size = strtonum($5)
            if (addr >= vaddr && addr < vaddr + size) print addr - vaddr + off
          }')
        printf '\xc3' | dd of="$so" bs=1 seek="$offset" conv=notrunc status=none
      done
    '';

  # `battlenet` and `hdt` share one prefix, Proton and umu setup, so they can
  # run in one container.
  mkLauncher =
    pkgs: name: text:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = with pkgs; [
        coreutils
        curl
        gawk
        gnugrep
        jq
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
        # GE-Proton from nixpkgs, so the flake lock pins it, with the
        # XWayland fix from protonFor. umu still
        # downloads the Steam runtime that this Proton build requires.
        export PROTONPATH="${protonFor pkgs}"
        # Fixes a blank Battle.net login window under Wine.
        export WINE_SIMULATE_WRITECOPY=1
        # Each umu launch gets its own container with its own wineserver.
        # This makes a launch expose its container and later launches join
        # it, so HDT can see Hearthstone. umu looks for a running container
        # for about five seconds before it starts a new one.
        export UMU_CONTAINER_NSENTER=1
        # A process that joins the container gets the environment of the
        # launch that started it, not its own. So HDT's settings are set here.
        # Proton's Xalia accessibility layer throws exceptions over HDT's WPF
        # windows. The Omarchy HDT launcher disables it too.
        export PROTON_USE_XALIA=0
        # HDT's WPF windows render black under DXVK's default D3D9 shader
        # model (phibkro/hdt-proton-hyprland). Only D3D9 apps read this, and
        # Battle.net and Hearthstone don't use D3D9.
        export DXVK_CONFIG="d3d9.shaderModel = 1"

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

        # Hyprland draws XWayland apps unscaled (force_zero_scaling), and Wine
        # reads its DPI from the registry once, when the session starts. So
        # each new session takes the DPI of the focused monitor's scale. Not
        # while the prefix runs: wineserver rewrites user.reg on exit.
        # From Omarchy's omarchy-launch-battlenet.
        match_dpi_to_monitor_scale() {
          local scale dpi registry
          scale=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true).scale') || return 0
          [[ $scale =~ ^[0-9]+(\.[0-9]+)?$ ]] || return 0
          dpi=$(awk -v scale="$scale" 'BEGIN { printf "%08x", scale * 96 + 0.5 }')

          # A fresh prefix leaves LogPixels unset under [Control Panel\\Desktop],
          # so add it after the key's #time line when it's missing.
          registry=$(mktemp "$prefix/user.reg.XXXXXX")
          chmod --reference="$prefix/user.reg" "$registry"
          awk -v value="\"LogPixels\"=dword:$dpi" '
            /^\[/ { desktop = ($0 ~ /^\[Control Panel\\\\Desktop\]/) }
            NR == FNR { if (desktop && /^"LogPixels"=/) has_value = 1; next }
            pending && !/^#time=/ { print value; pending = 0 }
            /^"LogPixels"=dword:[0-9a-f]+$/ { print value; next }
            { print }
            pending { print value; pending = 0 }
            desktop && /^\[/ && !has_value { pending = 1 }
            END { if (pending) print value }
          ' "$prefix/user.reg" "$prefix/user.reg" >"$registry"
          mv "$registry" "$prefix/user.reg"
        }

        # Wine docks tray icons into an XEmbed tray. Hyprland has none, and
        # Waybar only speaks StatusNotifierItem, so Wine draws its own tray
        # window in the top-left corner. ShowSystray=0 drops that window but
        # still docks if a tray appears. The keys are literal: ENVIRON skips
        # awk's escape processing.
        hide_wine_systray() {
          local registry
          registry=$(mktemp "$prefix/user.reg.XXXXXX")
          chmod --reference="$prefix/user.reg" "$registry"
          key='[Software\\Wine\\Explorer]' value='"ShowSystray"=dword:00000000' awk '
            BEGIN { key = ENVIRON["key"]; value = ENVIRON["value"] }
            /^\[/ {
              if (section && !done) { print value; done = 1 }
              section = (index($0, key) == 1)
            }
            section && /^"ShowSystray"=/ { if (!done) { print value; done = 1 }; next }
            { print }
            END {
              if (section && !done) { print value; done = 1 }
              if (!done) { print ""; print key; print value }
            }
          ' "$prefix/user.reg" >"$registry"
          mv "$registry" "$prefix/user.reg"
        }

        # HDT turns on background mode for new installs. That mode keeps HDT
        # in the tray when closed, forces self-updates, and restarts HDT in
        # the background to apply them. Restarts skip the hdt launcher, so
        # they lose the overlay fix and draw black. HDT can't manage its Run
        # key under Wine, so the key the installer left starts HDT with every
        # session. Keep HDT to explicit starts, and leave updates manual.
        restrain_hdt() {
          local registry config="$prefix/${hdtConfig}" setting
          registry=$(mktemp "$prefix/user.reg.XXXXXX")
          chmod --reference="$prefix/user.reg" "$registry"
          key='[Software\\Microsoft\\Windows\\CurrentVersion\\Run]' awk '
            BEGIN { key = ENVIRON["key"] }
            /^\[/ { section = (index($0, key) == 1) }
            section && /^"Hearthstone Deck Tracker"=/ { next }
            { print }
          ' "$prefix/user.reg" >"$registry"
          mv "$registry" "$prefix/user.reg"

          [[ -f $config ]] || return 0
          for setting in BackgroundBehavior=Custom BackgroundModeOptedOut=true CheckForUpdates=false \
            StartWithWindows=false StartWithWindowsOptedOut=true CloseToTray=false MinimizeToTray=false; do
            name=''${setting%%=*} value=''${setting#*=} awk '
              BEGIN { name = ENVIRON["name"]; element = "  <" name ">" ENVIRON["value"] "</" name ">" }
              $0 ~ "^[ \t]*<" name "[ >/]" { print element; done = 1; next }
              /^<\/Config>/ && !done { print element; done = 1 }
              { print }
            ' "$config" >"$config.tmp"
            mv "$config.tmp" "$config"
          done
        }

        apply_session_settings() {
          if [[ -f $prefix/user.reg ]] && ! prefix_running; then
            match_dpi_to_monitor_scale
            hide_wine_systray
            restrain_hdt
          fi
        }
        apply_session_settings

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
        fail() {
          notify-send --urgency=critical "Battle.net" "Setup failed. See $log"
          exit 1
        }

        # The installer starts Battle.net in its own session, so the prefix
        # must have the DPI and tray settings before it runs. Proton builds
        # the prefix on its first launch, and wineboot is the smallest launch.
        PROTON_VERB=run umu-run wineboot || fail
        for _ in $(seq 30); do prefix_running || break; sleep 1; done
        prefix_running && fail
        apply_session_settings

        if ! curl --fail --location --retry 3 --output "$cache/Battle.net-Setup.exe" "${installerUrl}" ||
          ! PROTON_VERB=run umu-run "$cache/Battle.net-Setup.exe"; then
          fail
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

      # Seeds settings before HDT's first start, and HDT keeps them. WPF
      # renders on the GPU through DXVK, which DXVK_CONFIG's shader model
      # fixes. In software, HDT redraws its game-sized overlay on the CPU and
      # took over two cores. Animations are off for the same reason.
      seedConfig = pkgs.writeText "hdt-config.xml" ''
        <?xml version="1.0" encoding="utf-8"?>
        <Config>
          <HearthstoneDirectory>C:\Program Files (x86)\Hearthstone</HearthstoneDirectory>
          <UseHardwareAcceleration>true</UseHardwareAcceleration>
          <UseAnimations>false</UseAnimations>
          <OverlayCardAnimations>false</OverlayCardAnimations>
          <OverlayCardAnimationsOpacity>false</OverlayCardAnimationsOpacity>
          <StartWithWindows>false</StartWithWindows>
          <BackgroundBehavior>Custom</BackgroundBehavior>
          <CheckForUpdates>false</CheckForUpdates>
        </Config>
      '';

      # Hyprland draws fully transparent XWayland pixels black, so the
      # overlay gets a 1/255 black background instead of none. The same fix
      # is in EQLogParser (8fec127) and phibkro/hdt-proton-hyprland. It also
      # realigns the overlay with the game after Hyprland floats it at a
      # default size.
      #
      # HDT dropped plugin support in 1.61 (30 Nov 2026), so this loads as the
      # AppDomainManager that HDT's exe.config names, before HDT's Main. It
      # reaches HDT through reflection, so it doesn't depend on HDT's version.
      # csc.exe from .NET 4.8 only accepts C# 5.
      fixName = "HyprlandOverlay";
      fixFile = "${fixName}.dll";
      fixSource = pkgs.writeText "HyprlandOverlay.cs" ''
        using System;
        using System.IO;
        using System.Reflection;
        using System.Threading;
        using System.Windows;
        using System.Windows.Media;
        using System.Windows.Threading;

        public sealed class ${fixName} : AppDomainManager
        {
            static readonly Brush AlphaFloor = Frozen(Color.FromArgb(1, 0, 0, 0));
            const BindingFlags Any = BindingFlags.Public | BindingFlags.NonPublic | BindingFlags.Static | BindingFlags.Instance;
            Window fixedOverlay;
            MethodInfo gameRect, updatePosition;
            bool logged;

            public override void InitializeNewDomain(AppDomainSetup setup)
            {
                if (!AppDomain.CurrentDomain.IsDefaultAppDomain())
                    return;
                // WPF isn't up yet. Wait for HDT's Application, then work on
                // its dispatcher.
                var wait = new Thread(WaitForApplication);
                wait.IsBackground = true;
                wait.Start();
            }

            void WaitForApplication()
            {
                try
                {
                    Application app;
                    while ((app = Application.Current) == null)
                        Thread.Sleep(500);
                    app.Dispatcher.BeginInvoke(new Action(delegate
                    {
                        var timer = new DispatcherTimer(DispatcherPriority.Background, app.Dispatcher);
                        timer.Interval = TimeSpan.FromMilliseconds(100);
                        timer.Tick += delegate { Tick(); };
                        timer.Start();
                    }));
                }
                catch (Exception e) { Log(e); }
            }

            void Tick()
            {
                try
                {
                    Window overlay = null;
                    foreach (Window window in Application.Current.Windows)
                        if (window.GetType().FullName == "Hearthstone_Deck_Tracker.Windows.OverlayWindow")
                            overlay = window;
                    if (overlay == null)
                        return;
                    if (overlay != fixedOverlay)
                    {
                        overlay.Background = AlphaFloor;
                        fixedOverlay = overlay;
                        var hdt = overlay.GetType().Assembly;
                        var user32 = hdt.GetType("Hearthstone_Deck_Tracker.User32");
                        gameRect = user32 == null ? null : user32.GetMethod("GetHearthstoneRect", Any, null, new[] { typeof(bool) }, null);
                        updatePosition = overlay.GetType().GetMethod("UpdatePosition", Any, null, Type.EmptyTypes, null);
                    }
                    if (gameRect == null || updatePosition == null)
                        return;
                    var game = gameRect.Invoke(null, new object[] { true });
                    double left = Get(game, "Left"), top = Get(game, "Top"), width = Get(game, "Width"), height = Get(game, "Height");
                    if (width > 0 && height > 0 &&
                        (overlay.Left != left || overlay.Top != top || overlay.Width != width || overlay.Height != height))
                        updatePosition.Invoke(overlay, null);
                }
                catch (Exception e) { Log(e); }
            }

            static double Get(object o, string name)
            {
                return Convert.ToDouble(o.GetType().GetProperty(name).GetValue(o, null));
            }

            // HDT must keep running, so errors only go to a log, once.
            void Log(Exception e)
            {
                if (logged)
                    return;
                logged = true;
                try
                {
                    var dir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "HearthstoneDeckTracker");
                    File.AppendAllText(Path.Combine(dir, "${fixName}.log"), DateTime.Now + " " + e + Environment.NewLine);
                }
                catch { }
            }

            static Brush Frozen(Color color)
            {
                var brush = new SolidColorBrush(color);
                brush.Freeze();
                return brush;
            }
        }
      '';
      # A missing assembly stops HDT from starting, so the config names it
      # only after the assembly is in place.
      fixConfig = ''<appDomainManagerAssembly value="${fixName}, Version=0.0.0.0, Culture=neutral, PublicKeyToken=null" /><appDomainManagerType value="${fixName}" />'';

      hdt = mkLauncher pkgs "hdt" ''
        hdt="$prefix/${hdtExe}"
        log="$cache/hdt.log"
        exec >>"$log" 2>&1
        echo "=== $(date) hdt $*"

        # Builds the overlay fix when its source changed, and puts it into
        # HDT's current/ with the exe.config entry that loads it. HDT's
        # self-updates replace current/, so this runs before every start.
        install_overlay_fix() {
          local data="$prefix/drive_c/users/steamuser/AppData/Roaming/HearthstoneDeckTracker"
          local current config started=0 net='C:\windows\Microsoft.NET\Framework64\v4.0.30319' src="${fixSource}"
          current=$(dirname "$hdt")
          config="$current/HearthstoneDeckTracker.exe.config"
          mkdir -p "$data"

          if [[ $(cat "$data/${fixFile}.stamp" 2>/dev/null) != "$src" ]]; then
            prefix_running || started=1
            rm -f "$data/${fixFile}"
            umu-run "$prefix/drive_c/windows/Microsoft.NET/Framework64/v4.0.30319/csc.exe" \
              /nologo /target:library \
              '/out:C:\users\steamuser\AppData\Roaming\HearthstoneDeckTracker\${fixFile}' \
              /r:System.Xaml.dll \
              "/r:$net\WPF\PresentationCore.dll" "/r:$net\WPF\PresentationFramework.dll" "/r:$net\WPF\WindowsBase.dll" \
              "Z:''${src//\//\\}" || true
            # A compile that started its own container leaves a wineserver
            # that HDT couldn't join. Let it exit first.
            if ((started)); then
              for _ in $(seq 30); do prefix_running || break; sleep 1; done
            fi
            if [[ ! -f "$data/${fixFile}" ]]; then
              notify-send "Hearthstone Deck Tracker" "Couldn't build the Hyprland overlay fix. See $log"
              return 0
            fi
            printf %s "$src" >"$data/${fixFile}.stamp"
          fi

          cmp -s "$data/${fixFile}" "$current/${fixFile}" || cp "$data/${fixFile}" "$current/${fixFile}"
          if [[ -f $config ]] && ! grep -qF '<appDomainManagerType' "$config"; then
            sed -i 's|<runtime>|&${fixConfig}|' "$config"
          fi
        }

        if [[ ! -f "$launcher" ]]; then
          notify-send "Hearthstone Deck Tracker" "Install Battle.net and Hearthstone first: start Battle.net from the menu."
          exit 1
        fi

        # HDT usually joins a running session, so don't wait for it to end.
        export PROTON_VERB=run

        if [[ -f "$hdt" ]]; then
          ensure_joinable "Hearthstone Deck Tracker"
          if ! pgrep -f 'HearthstoneDeckTracker\.exe' >/dev/null; then
            install_overlay_fix
          fi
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

        # The official installer. It starts HDT when it finishes. Later
        # updates are manual, through HDT's "Check for updates".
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
