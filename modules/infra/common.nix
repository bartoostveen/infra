{
  pkgs,
  config,
  lib,
  inputs,
  smallPkgs,
  ...
}:

let
  inherit (builtins)
    pathExists
    ;

  inherit (lib)
    mkOption
    mkDefault
    types
    mkAfter
    ;

  inherit (types)
    attrsOf
    attrs
    ;
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    inputs.nix-oci-lock.nixosModules.default
    ../sops-age-keygen.nix
  ];

  options.infra = {
    extraScrapeConfigs = mkOption {
      description = "List of targets that can be monitored by Prometheus on this host";
      type = attrsOf attrs;
      default = { };
    };
  };

  config = {
    nix.settings.experimental-features = [
      "nix-command"
      "flakes"
      "pipe-operators"
    ];

    nix.channel.enable = lib.mkForce false;
    nix.gc.automatic = lib.mkForce false;

    nix.settings.nix-path = [ "nixpkgs=${inputs.nixpkgs}" ];

    boot.loader.grub = {
      enable = true;

      efiSupport = true;
      efiInstallAsRemovable = true;
    };

    boot.kernelPackages = smallPkgs.linuxKernel.packages.linux_7_4;

    hardware.facter =
      let
        path = ./../../machines/${config.networking.hostName}.json;
      in
      if pathExists path then
        {
          enable = true;
          reportPath = path;
        }
      else
        { };

    networking.useNetworkd = lib.mkForce true;
    networking.firewall.enable = lib.mkForce true;

    services.dbus.implementation = "dbus";

    services.journald.settings.Journal.SystemMaxUse = "1G";

    services.openssh.enable = lib.mkDefault true;
    systemd.services.sshd.serviceConfig.MemoryMin = "100M";

    users.users.root.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMdc+Tbt0d+pHMYrDjrT3Ui09NV38T3bFWk/OMEL4Dp6 u0_a374@bart-phone"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAJ38XOn6VETxKPzT5SS1s3GexJmUV4P9aTNSe71DpFW bart@bart-pc"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE4zwjOqILG37umIJNYYSMjveYzmwjOw/pTdfLbcsaSP bart@bart-laptop-new"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEFHyCsYt3lNVF8hvIEmWARGKBs5SQB2vPSF0e1+Vw0J vault@bartoostveen.nl"
    ];

    services.redis.package = lib.mkDefault pkgs.valkey;

    programs.nh = {
      enable = lib.mkDefault true;
      clean = {
        enable = true;
        extraArgs = "--keep 3 --optimise";
        dates = "weekly";
      };
    };

    programs.nix-oci-lock = {
      enable = true;
      lockFile = ../../oci-lock.json;
    };

    services.prometheus.exporters.postgres.runAsLocalSuperUser = mkDefault true;

    services.mysql.package = pkgs.mariadb_114;

    services.postgresql = {
      package = pkgs.postgresql_19;
      identMap = mkAfter ''
        # arbitraryMapName	systemUser	DBUser
        superuser_map		root		postgres
        superuser_map		postgres  	postgres

        # Let other names login as themselves
        superuser_map		/^(.*)$		\1
      '';
    };

    swapDevices = [
      {
        device = "/var/lib/swapfile";
        size = 4096;
      }
    ];
    zramSwap.enable = true;

    documentation.nixos.enable = false;

    sops.age.keyFile = "/var/lib/sops-nix/key.txt";

    environment = {
      systemPackages = [
        pkgs.curl
        pkgs.iftop
        pkgs.wget
        # https://nixos.org/manual/nixos/unstable/#module-services-postgres-upgrading
      ]
      ++ (
        let
          cfg = config.services.postgresql;
          # nixos/modules/services/databases/postgresql.nix
          newPostgresUnwrapped = pkgs.postgresql_19;
          withJit = if cfg.enableJIT then newPostgresUnwrapped.withJIT else newPostgresUnwrapped.withoutJIT;
          newPostgres = if cfg.extensions == [ ] then withJit else withJit.withPackages cfg.extensions;
        in
        lib.optional (newPostgres.version != cfg.finalPackage.version && config.services.postgresql.enable)
          (
            pkgs.writeScriptBin "upgrade-pg-cluster" ''
              set -eux

              pushd /var/lib/postgresql
              systemctl stop postgresql

              export NEWDATA="/var/lib/postgresql/${newPostgres.psqlSchema}"
              export NEWBIN="${newPostgres}/bin"

              export OLDDATA="${cfg.dataDir}"
              export OLDBIN="${cfg.finalPackage}/bin"

              install -d -m 0700 -o postgres -g postgres "$NEWDATA"
              cd "$NEWDATA"
              sudo -u postgres "$NEWBIN/initdb" -D "$NEWDATA" ${lib.escapeShellArgs cfg.initdbArgs}

              sudo -u postgres "$NEWBIN/pg_upgrade" \
                --old-datadir "$OLDDATA" --new-datadir "$NEWDATA" \
                --old-bindir "$OLDBIN" --new-bindir "$NEWBIN" \
                "$@"

              rm delete_old_cluster.sh || true
              popd
            ''
          )
      );
      variables.NH_SHOW_ACTIVATION_LOGS = 1;
    };
  };
}
