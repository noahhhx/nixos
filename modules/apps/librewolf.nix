{ ... }:
let
  prefs = {
    # The built-in Dark theme.
    "extensions.activeThemeID" = "firefox-compact-dark@mozilla.org";
    "browser.theme.toolbar-theme" = 0;
    "ui.systemUsesDarkTheme" = true;
    "browser.theme.content-theme" = 0;
    # Teams sends camera and screen video as H.264. LibreWolf disables the
    # plugin that encodes it, so other participants see no video.
    "media.gmp-gmpopenh264.enabled" = true;
    # LibreWolf clears cookies and site data on exit. Keep them so logins persist.
    "privacy.sanitize.sanitizeOnShutdown" = false;
  };

  # Extensions to install from addons.mozilla.org, as add-on ID = AMO slug.
  # LibreWolf's own policy already installs uBlock Origin.
  extensions = {
    "{446900e4-71c2-419f-a6a7-df9c091e268b}" = "bitwarden-password-manager";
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
            # The wrapper merges this into LibreWolf's own policies.json.
            extraPolicies.ExtensionSettings = lib.mapAttrs (_id: slug: {
              install_url = "https://addons.mozilla.org/firefox/downloads/latest/${slug}/latest.xpi";
              installation_mode = "normal_installed";
            }) extensions;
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
