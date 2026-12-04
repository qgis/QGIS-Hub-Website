{
  perSystem =
    {
      geoEnv,
      nodejs,
      pkgs,
      python,
      pythonEnv,
      ...
    }:

    let
      staticAssets = pkgs.callPackage ../static-assets.nix { inherit nodejs; };

      qgis-hub = pkgs.callPackage ../package.nix {
        inherit
          geoEnv
          python
          pythonEnv
          staticAssets
          ;
      };
    in

    {
      packages = {
        inherit qgis-hub;
        default = qgis-hub;
      };
    };
}
