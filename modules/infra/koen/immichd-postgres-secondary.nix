{
  config,
  flakeRoot,
  ...
}:

{
  virtualisation.oci-containers.containers.immichd-secondary-db = {
    # renovate: datasource=docker
    image = "ghcr.io/immich-app/postgres:19-vectorchord1.5.0";
    environment = {
      POSTGRES_USER = "immichd-secondary";
      POSTGRES_DB = "immichd-secondary";
      POSTGRES_INITDB_ARGS = "--data-checksums";
    };
    environmentFiles = [ config.sops.secrets.immichd-secondary-db-env.path ];
    volumes = [
      "immichd-secondary-db-data:/var/lib/postgresql"
      "${config.sops.secrets.immichd-secondary-db-conf.path}:/etc/postgresql/postgresql.override.conf"
    ];
    ports = [ "10.94.8.128:5432:5432" ];
  };

  systemd.services.podman-immichd-secondary-db = {
    after = [ "sops-install-secrets.service" ];
    requires = [ "sops-install-secrets.service" ];
  };

  sops.secrets.immichd-secondary-db-env = {
    sopsFile = /${flakeRoot}/secrets/immichd-secondary-db.env.vector.secret;
    format = "binary";
    restartUnits = [ "podman-immichd-secondary-db.service" ];
  };

  sops.secrets.immichd-secondary-db-conf = {
    sopsFile = /${flakeRoot}/secrets/immichd-secondary-db.conf.vector.secret;
    format = "binary";
    restartUnits = [ "podman-immichd-secondary-db.service" ];
  };
}
