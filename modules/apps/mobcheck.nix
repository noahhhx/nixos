# The MobCheck RuneLite plugin (https://github.com/xuanmn/MobCheck), built from
# the `mobcheck` flake input and sideloaded through runelite.sideloadedPlugins.
#
# Bump upstream:  nix flake update mobcheck
# Only when upstream changed its dependencies, regenerate the lock data:
#   nix build .#mobcheck.mitmCache.updateScript -o /tmp/mobcheck-update && /tmp/mobcheck-update
# which rewrites modules/apps/_mobcheck-deps.json. Run it from the repo root.
{ inputs, ... }:
{
  perSystem =
    { pkgs, ... }:
    let
      gradle = pkgs.gradle_8.override { java = pkgs.jdk21; };
      src = inputs.mobcheck;
      # lastModifiedDate is YYYYMMDDhhmmss.
      date = builtins.substring 0 8 src.lastModifiedDate;
    in
    {
      packages.mobcheck = pkgs.stdenv.mkDerivation (finalAttrs: {
        pname = "mobcheck";
        version = "1.0.0-unstable-${date}";
        inherit src;

        nativeBuildInputs = [ gradle ];

        mitmCache = gradle.fetchDeps {
          pkg = finalAttrs.finalPackage;
          data = ./_mobcheck-deps.json;
        };

        # The plain jar has no runtime dependencies; shadowJar would bundle the client.
        gradleBuildTask = "jar";
        doCheck = true;
        gradleCheckTask = "test";
        # Gradle prints nothing for passing tests; show what ran.
        postCheck = ''
          grep -h -o '<testsuite [^>]*' build/test-results/test/*.xml
        '';

        installPhase = ''
          runHook preInstall
          install -Dm644 build/libs/mob_check-*.jar $out/share/runelite/sideloaded-plugins/mob_check.jar
          runHook postInstall
        '';

        meta = {
          description = "MobCheck RuneLite plugin";
          homepage = "https://github.com/xuanmn/MobCheck";
          sourceProvenance = with pkgs.lib.sourceTypes; [
            fromSource
            binaryBytecode # mitm cache
          ];
        };
      });
    };
}
