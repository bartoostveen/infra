{
  pkgs,
  config,
  lib,
  options,
  inputs,
  smallPkgs,
  ...
}:

let
  inherit (builtins)
    # keep-sorted start
    all
    pathExists
    # keep-sorted end
    ;

  inherit (lib)
    # keep-sorted start
    any
    attrValues
    escapeShellArgs
    getExe
    mkAfter
    mkDefault
    mkForce
    mkIf
    mkOption
    optional
    types
    # keep-sorted end
    ;

  inherit (types)
    # keep-sorted start
    listOf
    str
    # keep-sorted end
    ;
in
{
  imports = [
    inputs.sops-nix.nixosModules.sops
    inputs.nix-oci-lock.nixosModules.default
    ./monitoring.nix
    ./serial.nix
    ../sops-age-keygen.nix
  ];

  options.infra.boot.consoles = mkOption {
    type = listOf str;
    default = [
      "ttyS0,115200"
    ]
    ++ (optional pkgs.stdenv.hostPlatform.isAarch "ttyAMA0,115200")
    ++ (optional pkgs.stdenv.hostPlatform.isRiscV64 "ttySIF0,115200")
    ++ [ "tty0" ];
    description = ''
      The Linux kernel console option allows you to configure various devices as
      consoles. The default setting will print kernel messages to graphical console (i.e. VGA/HDMI)
      but also enables serial console output on the first serial port (ttyS0) at 115200.
    '';
  };

  config = {
    assertions =
      let
        validUsers = users: users == [ ] || users == [ "root" ];
        validGroups = groups: groups == [ ] || groups == [ "wheel" ];
        validUserGroups = all (
          r: validUsers (r.users or [ ]) && validGroups (r.groups or [ ])
        ) config.security.sudo.extraRules;
      in
      [
        {
          assertion = config.security.sudo.execWheelOnly -> validUserGroups;
          message = "Some definitions in `security.sudo.extraRules` refer to users other than 'root' or groups other than 'wheel'. Disable `config.security.sudo.execWheelOnly`, or adjust the rules.";
        }
      ];

    nix = {
      channel.enable = mkForce false;

      daemonCPUSchedPolicy = mkDefault "batch";
      daemonIOSchedClass = mkDefault "idle";
      daemonIOSchedPriority = mkDefault 7;

      gc.automatic = mkForce false;
      optimise.automatic = mkDefault (!config.boot.isContainer);

      settings = {
        builders-use-substitutes = true;
        connect-timeout = mkDefault 5;
        experimental-features = [
          "nix-command"
          "flakes"
          "pipe-operators"
        ]
        ++ [
          "nix-command"
          "flakes"
        ];
        fallback = true;
        max-free = mkDefault (3000 * 1024 * 1024);
        min-free = mkDefault (512 * 1024 * 1024);
        nix-path = [ "nixpkgs=${inputs.nixpkgs}" ];
        trusted-users = [ "@wheel" ];
      };
    };

    services.userborn.enable = mkIf (
      !(
        (options.environment ? persistence)
        || (any (u: u.subUidRanges != [ ] || u.autoSubUidGidRange) (attrValues config.users.users))
      )
    ) (mkDefault true);

    boot.tmp.cleanOnBoot = mkDefault true;

    networking = {
      firewall = {
        allowPing = true;
        enable = mkForce true;
        logRefusedConnections = mkDefault false;
      };
      hostId = mkDefault "8425e349";
      useNetworkd = mkForce true;
    };

    systemd.services.NetworkManager-wait-online.enable = false;
    systemd.network.wait-online.enable = false;
    systemd.services.systemd-networkd.stopIfChanged = false;
    systemd.services.systemd-resolved.stopIfChanged = false;

    services.openssh.settings = {
      X11Forwarding = false;
      KbdInteractiveAuthentication = false;
      PasswordAuthentication = false;
      UseDns = false;
      StreamLocalBindUnlink = true;
    };

    security.sudo = {
      execWheelOnly = true;
      extraConfig = ''
        Defaults lecture = never
      '';
    };

    system.preSwitchChecks.detectHostnameChange = mkIf (config.networking.hostName != "") ''
      detectHostnameChange() {
        local actual
        actual="$(< /proc/sys/kernel/hostname)"

        # Ignore if the system is getting installed
        # https://github.com/nix-community/nixos-images/blob/2fc023e024c0a5e8e98ae94363dbf2962da10886/nix/installer.nix#L12-L13
        if [[ ! -e /run/booted-system || "$actual" == "nixos-installer" ]]; then
          return
        fi

        desired="${config.networking.hostName}"

        if [[ "$actual" = "$desired" ]]; then
          return
        fi

        # Useful for automation
        if [[ "''${EXPECTED_HOSTNAME:-}" = "$desired" ]]; then
          return
        fi

        log() {
          echo "$*" >&2
        }

        log "WARNING: machine hostname change detected from '$actual' to '$desired'"
        log
        log "Are you deploying on the right host?"
        log
        log "Type YES to continue:"
        read -r reply
        if [[ $reply != YES ]]; then
          echo "aborting"
          exit 1
        fi
      }
      detectHostnameChange
    '';

    system.preSwitchChecks.update-diff = ''
      incoming="''${1-}"
      if [[ -e /run/current-system && -e "''${incoming-}" ]]; then
        echo "--- diff to current-system"
        ${getExe pkgs.dix} diff /run/current-system "''${incoming-}"
        echo "---"
      fi
    '';

    services.zfs = mkIf config.boot.zfs.enabled {
      autoSnapshot.enable = mkDefault true;
      autoSnapshot.monthly = mkDefault 1;
      autoScrub.enable = mkDefault true;
    };

    programs.ssh.knownHosts = {
      "github.com".publicKey =
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
      "gitlab.com".publicKey =
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAfuCHKVTjquxvt6CM6tdG4SLp1Btn/nOeHHE5UOzRdf";
      "git.sr.ht".publicKey =
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMZvRd4EtM7R+IHVMWmDkVU3VLQTSwQDSAvW0t2Tkj60";
    };

    systemd.services.nix-daemon.serviceConfig.OOMScoreAdjust = mkDefault 250;
    systemd.services.nix-gc.serviceConfig = {
      CPUSchedulingPolicy = "batch";
      IOSchedulingClass = "idle";
      IOSchedulingPriority = 7;
    };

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

    services.dbus.implementation = "dbus";

    services.journald.settings.Journal.SystemMaxUse = "1G";

    services.openssh.enable = mkDefault true;
    systemd.services.sshd.serviceConfig.MemoryMin = "100M";

    users.users.root.openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMdc+Tbt0d+pHMYrDjrT3Ui09NV38T3bFWk/OMEL4Dp6 u0_a374@bart-phone"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAJ38XOn6VETxKPzT5SS1s3GexJmUV4P9aTNSe71DpFW bart@bart-pc"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE4zwjOqILG37umIJNYYSMjveYzmwjOw/pTdfLbcsaSP bart@bart-laptop-new"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEFHyCsYt3lNVF8hvIEmWARGKBs5SQB2vPSF0e1+Vw0J vault@bartoostveen.nl"
    ];

    services.redis.package = mkDefault pkgs.valkey;

    programs.nh = {
      enable = mkDefault true;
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

    documentation = {
      enable = mkDefault false;
      doc.enable = mkDefault false;
      info.enable = mkDefault false;
      man.enable = mkDefault false;
      nixos.enable = mkDefault false;
    };

    sops.age.keyFile = "/var/lib/sops-nix/key.txt";

    environment = {
      ldso32 = null;
      systemPackages = [
        (config.programs.git.package or pkgs.gitMinimal)
        # keep-sorted start
        pkgs.curl
        pkgs.dnsutils
        pkgs.htop
        pkgs.iftop
        pkgs.jq
        pkgs.tmux
        pkgs.wget
        # keep-sorted end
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
        optional (newPostgres.version != cfg.finalPackage.version && config.services.postgresql.enable) (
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
            sudo -u postgres "$NEWBIN/initdb" -D "$NEWDATA" ${escapeShellArgs cfg.initdbArgs}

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
