let
  # Official release builds: building from source needs Zig and a vendored
  # ghostty build. `nix flake update` never moves these pins;
  # scripts/update-herdr rewrites them from each release's manifest.
  inherit (builtins.fromJSON (builtins.readFile ./_herdr-releases.json)) core app;

  release =
    pkgs: kind: r:
    let
      system = pkgs.stdenv.hostPlatform.system;
    in
    pkgs.fetchurl {
      url = "https://releases.herdr.dev/${kind}/${r.version}/herdr-${kind}-linux-${pkgs.stdenv.hostPlatform.parsed.cpu.name}.tar.gz";
      sha256 = r.sha256.${system} or (throw "herdr: no ${kind} release for ${system}");
    };

  herdrCore =
    pkgs:
    pkgs.stdenvNoCC.mkDerivation {
      pname = "herdr-core";
      inherit (core) version;
      src = release pkgs "core" core;
      sourceRoot = ".";
      # A static-pie binary; its ELF build id names the running build, so keep its bytes.
      dontStrip = true;
      dontPatchELF = true;
      installPhase = ''
        install -Dm755 herdr-core $out/bin/herdr-core
        ln -s herdr-core $out/bin/hc
        install -Dm644 LICENSE THIRD-PARTY-NOTICES -t $out/share/licenses/herdr-core
      '';
      meta.mainProgram = "hc";
    };

  herdrApp =
    pkgs: hc:
    pkgs.stdenv.mkDerivation {
      pname = "herdr-app";
      inherit (app) version;
      src = release pkgs "app" app;
      nativeBuildInputs = with pkgs; [
        autoPatchelfHook
        makeWrapper
        copyDesktopItems
      ];
      buildInputs = with pkgs; [
        libxcb
        libxkbcommon
        stdenv.cc.cc.lib
      ];
      runtimeDependencies = with pkgs; [
        vulkan-loader
        wayland
        libGL
        libxkbcommon
      ];
      desktopItems = [
        (pkgs.makeDesktopItem {
          name = "herdr-app";
          desktopName = "Herdr";
          comment = "Terminals and coding agents that keep running";
          exec = "herdr-app";
          icon = "herdr-app";
          categories = [ "Development" ];
          startupWMClass = "herdr-app";
        })
      ];
      # The app self-updates only when herdr-app.svg sits beside its binary
      # (update.rs find_root), so the icon goes to share/ and never next to it.
      # PATH: the core from this same generation, a fallback after the profile's hc.
      # HERDR_TELEMETRY=0 turns off the app's usage reports.
      installPhase = ''
        runHook preInstall
        install -Dm755 herdr-app $out/bin/herdr-app
        install -Dm644 herdr-app.svg $out/share/icons/hicolor/scalable/apps/herdr-app.svg
        install -Dm644 LICENSE THIRD-PARTY-NOTICES -t $out/share/licenses/herdr-app
        wrapProgram $out/bin/herdr-app \
          --suffix PATH : ${hc}/bin \
          --set HERDR_TELEMETRY 0
        runHook postInstall
      '';
      meta.mainProgram = "herdr-app";
    };
in
{
  # The core enables linger itself (loginctl enable-linger) on first start, so
  # terminals outlive a logout; declare it instead of leaving it imperative.
  flake.modules.nixos.herdr = {
    users.users.noah.linger = true;
  };

  flake.modules.homeManager.herdr =
    { pkgs, ... }:
    let
      hc = herdrCore pkgs;
    in
    {
      home.packages = [
        hc
        (herdrApp pkgs hc)
      ];
    };
}
