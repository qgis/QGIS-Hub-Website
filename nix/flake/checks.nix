{
  perSystem =
    {
      geoEnv,
      lib,
      pkgs,
      postgresql,
      pythonEnv,
      self',
      ...
    }:

    let
      qgis-hub = self'.packages.qgis-hub;
    in

    {
      checks = {
        django-tests = pkgs.runCommand "django-tests" (
          geoEnv
          // {
            nativeBuildInputs = [
              postgresql
              pythonEnv
            ];

            app = qgis-hub;
          }
        ) (builtins.readFile ../tests/django-tests.sh);
      }
      # A virtual machine needs KVM, so this one cannot run on darwin.
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        nixos-service = pkgs.callPackage ../tests/nixos-service.nix {
          inherit postgresql qgis-hub;
        };
      };
    };
}
