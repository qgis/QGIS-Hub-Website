# The deployable application: a manage.py wrapper and a uWSGI entry point.
{
  lib,
  stdenv,
  makeWrapper,
  uwsgi,
  geoEnv,
  python,
  pythonEnv,
  staticAssets,
}:

let
  geoEnvFlags = lib.concatStringsSep " " (lib.mapAttrsToList (n: v: "--set ${n} ${v}") geoEnv);

  # uWSGI embeds its own interpreter, so the application's dependencies go on
  # PYTHONPATH in the wrapper below rather than into this build.
  uwsgiWithPython = uwsgi.override {
    plugins = [ "python3" ];
    python3 = python;
  };

  # Local state that a path: evaluation would otherwise copy into the
  # world-readable store. settings_local.py can hold secrets.
  localState = lib.fileset.unions (
    map lib.fileset.maybeMissing [
      ../qgis-app/node_modules
      ../qgis-app/qgis_repos
      ../qgis-app/settings_local.py
      ../qgis-app/static/bundles
      ../qgis-app/webpack-stats.json
      ../qgis-app/whoosh_index
    ]
  );
in
stdenv.mkDerivation {
  pname = "qgis-hub";
  version = lib.fileContents ../qgis-app/.version;

  # Only the Django project. Dependencies come from pythonEnv, the bundles from
  # staticAssets, and uploads and the search index from the deployment's state.
  src = lib.fileset.toSource {
    root = ../.;
    fileset = lib.fileset.difference ../qgis-app localState;
  };

  nativeBuildInputs = [ makeWrapper ];

  dontConfigure = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    appdir=$out/share/qgis-hub/qgis-app
    mkdir -p "$(dirname "$appdir")"
    cp -r qgis-app "$appdir"

    # settings_docker.py looks for the stats file next to itself, and the
    # bundles sit inside STATICFILES_DIRS so collectstatic picks them up.
    mkdir -p "$appdir/static/bundles"
    cp -r ${staticAssets}/bundles/. "$appdir/static/bundles/"
    cp ${staticAssets}/webpack-stats.json "$appdir/webpack-stats.json"

    mkdir -p $out/bin

    makeWrapper ${pythonEnv}/bin/python $out/bin/qgis-hub-manage \
      --add-flags "$appdir/manage.py" \
      --prefix PYTHONPATH : "$appdir" \
      --set-default DJANGO_SETTINGS_MODULE settings_docker \
      ${geoEnvFlags}

    makeWrapper ${uwsgiWithPython}/bin/uwsgi $out/bin/qgis-hub-uwsgi \
      --prefix PYTHONPATH : "$appdir" \
      --prefix PYTHONPATH : "${pythonEnv}/${python.sitePackages}" \
      --set-default DJANGO_SETTINGS_MODULE settings_docker \
      ${geoEnvFlags} \
      --chdir "$appdir"

    runHook postInstall
  '';

  # Catches import errors at build time rather than on the deployment host.
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    export HOME=$TMPDIR
    export MEDIA_ROOT=$TMPDIR/media
    export STATIC_ROOT=$TMPDIR/static
    export WHOOSH_INDEX_PATH=$TMPDIR/search/whoosh_index
    mkdir -p "$MEDIA_ROOT" "$STATIC_ROOT"

    $out/bin/qgis-hub-manage check
    $out/bin/qgis-hub-uwsgi --version >/dev/null

    runHook postInstallCheck
  '';

  # Facts a deployment would otherwise hardcode. Reading them off the
  # derivation stops several host configurations drifting apart.
  passthru = {
    manageProgram = "qgis-hub-manage";
    uwsgiProgram = "qgis-hub-uwsgi";

    wsgiModule = "wsgi";
    settingsModule = "settings_docker";

    uwsgiIni = ./uwsgi.ini;

    # Build on its own with: nix build .#qgis-hub.staticAssets
    inherit staticAssets;
  };

  meta = {
    description = "QGIS Hub, the Django application behind hub.qgis.org";
    homepage = "https://github.com/qgis/QGIS-Hub-Website";
    mainProgram = "qgis-hub-uwsgi";
  };
}
