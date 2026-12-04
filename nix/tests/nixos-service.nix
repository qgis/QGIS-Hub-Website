# Runs the closure under a real systemd. nginx and ACME stay out on purpose,
# because the infrastructure's qgis.djangoApp module owns them.
{
  testers,
  writeText,
  postgresql,
  qgis-hub,
}:

let
  database = "qgishub";
  stateDir = "/var/lib/qgis-hub";

  serviceEnvironment = {
    DEBUG = "False";
    DOMAIN_NAME = "127.0.0.1";
    DB_NAME = database;
    DB_USER = database;
    DB_HOST = "/run/postgresql";
    MEDIA_ROOT = "${stateDir}/media";
    STATIC_ROOT = "${stateDir}/static";
    WHOOSH_INDEX_PATH = "${stateDir}/search/whoosh_index";
    # Absent here. On a host it carries the secrets.
    DJANGO_LOCAL_SETTINGS = "${stateDir}/settings_local.py";
  };
in
testers.runNixOSTest {
  name = "qgis-hub-service";

  nodes.machine = {
    # PostgreSQL and uWSGI together need more than the default.
    virtualisation.memorySize = 2048;

    services.postgresql = {
      enable = true;
      package = postgresql;
      initialScript = writeText "postgis.sql" ''
        \c template1
        CREATE EXTENSION postgis;
      '';
      ensureDatabases = [ database ];
      ensureUsers = [
        {
          name = database;
          ensureDBOwnership = true;
        }
      ];
    };

    users.users.${database} = {
      isSystemUser = true;
      group = database;
    };
    users.groups.${database} = { };

    systemd.services.qgis-hub-migrate = {
      description = "QGIS Hub database migration";
      wantedBy = [ "multi-user.target" ];
      requires = [ "postgresql.target" ];
      after = [ "postgresql.target" ];
      environment = serviceEnvironment;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = database;
        StateDirectory = "qgis-hub";
      };
      script = ''
        ${qgis-hub}/bin/${qgis-hub.manageProgram} migrate --noinput
        ${qgis-hub}/bin/${qgis-hub.manageProgram} collectstatic --noinput
      '';
    };

    systemd.services.qgis-hub = {
      description = "QGIS Hub";
      wantedBy = [ "multi-user.target" ];
      requires = [ "qgis-hub-migrate.service" ];
      after = [ "qgis-hub-migrate.service" ];
      environment = serviceEnvironment;
      serviceConfig = {
        User = database;
        StateDirectory = "qgis-hub";
        # Two workers, not the eight the shipped ini asks for.
        ExecStart = ''
          ${qgis-hub}/bin/${qgis-hub.uwsgiProgram} \
            --ini ${qgis-hub.uwsgiIni} \
            --http-socket 127.0.0.1:8000 \
            --need-app \
            --workers 2 \
            --cheaper 0
        '';
      };
    };
  };

  testScript = ''
    import json

    machine.wait_for_unit("qgis-hub-migrate.service")
    machine.wait_for_unit("qgis-hub.service")
    machine.wait_for_open_port(8000)

    json.loads(machine.succeed("curl --fail --silent http://127.0.0.1:8000/api/v1/resources/"))
  '';
}
