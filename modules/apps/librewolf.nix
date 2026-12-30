{ ... }:
let
  prefs = {
    "ui.systemUsesDarkTheme" = true;
    "browser.theme.content-theme" = 0;
    # Teams sends camera and screen video as H.264. LibreWolf disables the
    # plugin that encodes it, so other participants see no video.
    "media.gmp-gmpopenh264.enabled" = true;
  };
in
{
  flake.modules.homeManager.librewolf =
    { lib, pkgs, ... }:
    let
      # LibreWolf also disables plugin downloads, so provide Cisco's binary here.
      # The URL and hash come from Firefox's gmp-sources/openh264.json.
      openh264Plugin =
        pkgs.runCommand "gmp-gmpopenh264-2.6.0"
          {
            src = pkgs.fetchurl {
              url = "https://ciscobinary.openh264.org/openh264-linux64-652bdb7719f30b52b08e506645a7322ff1b2cc6f.zip";
              hash = "sha512-9SRr8U0Dit9M4MQ2AmKrcivD3kIg8EfD1UK0xWQHS0h33IZZ4xJcUXHHSefOk/IMxjd3614VOelgZwy8XzCshQ==";
            };
            nativeBuildInputs = [ pkgs.unzip ];
          }
          ''
            mkdir -p "$out/gmp-gmpopenh264"
            unzip "$src" -d "$out/gmp-gmpopenh264/2.6.0"
          '';
    in
    {
      programs.librewolf = {
        enable = true;
        # home-manager's `settings` writes ~/.librewolf/librewolf.overrides.cfg,
        # which this build never reads. extraPrefs lands in mozilla.cfg instead.
        package =
          (pkgs.librewolf.override {
            extraPrefs = lib.concatStrings (
              lib.mapAttrsToList (name: value: ''
                defaultPref("${name}", ${builtins.toJSON value});
              '') prefs
            );
          }).overrideAttrs
            (old: {
              makeWrapperArgs = old.makeWrapperArgs ++ [
                "--set"
                "MOZ_GMP_PATH"
                "${openh264Plugin}/gmp-gmpopenh264/2.6.0"
              ];
            });
      };

      xdg.mimeApps = {
        enable = true;
        defaultApplications = {
          "text/html" = "librewolf.desktop";
          "application/xhtml+xml" = "librewolf.desktop";
          "x-scheme-handler/http" = "librewolf.desktop";
          "x-scheme-handler/https" = "librewolf.desktop";
        };
      };
    };
}
