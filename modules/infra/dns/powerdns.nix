{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:

let
  cfg = config.infra.powerdns;

  inherit (lib)
    # keep-sorted start
    concatStringsSep
    escapeShellArg
    getExe
    mapAttrs
    mapAttrsToList
    mkAfter
    mkEnableOption
    mkIf
    mkOption
    optionalString
    types
    # keep-sorted end
    ;

  inherit (types)
    # keep-sorted start
    attrsOf
    bool
    enum
    lines
    listOf
    path
    str
    submodule
    # keep-sorted end
    ;

  stateDir = "/var/lib/pdns";
  dbPath = "${stateDir}/pdns.sqlite3";
  socketDir = "/run/pdns";
  zonesStateDir = "${stateDir}/zones";

  zoneFiles = mapAttrs (name: zone: pkgs.writeText "${name}.zone" (toString zone)) cfg.zones;

  initScript = pkgs.writeShellApplication {
    name = "pdns-init";
    runtimeInputs = [
      pkgs.sqlite
      pkgs.pdns
      pkgs.gnugrep
    ];
    text = ''
      if [ ! -f "${dbPath}" ]; then
        sqlite3 "${dbPath}" < "${pkgs.pdns}/share/doc/pdns/schema.sqlite3.sql"
      fi

      ${optionalString (cfg.role == "autosecondary" && cfg.autoprimaries != [ ]) ''
        existing_aps="$(pdnsutil --config-dir=/etc/pdns autoprimary list 2>/dev/null || true)"
        ${concatStringsSep "\n" (
          map (ap: ''
            if ! printf '%s\n' "$existing_aps" | grep -qF ${escapeShellArg "IP=${ap.ip}, NS=${ap.nameserver},"}; then
              pdnsutil --config-dir=/etc/pdns autoprimary add ${escapeShellArg ap.ip} ${escapeShellArg ap.nameserver} ${escapeShellArg ap.account}
            fi
          '') cfg.autoprimaries
        )}
      ''}

      ${optionalString
        (cfg.role == "autosecondary" && cfg.secondaryZones != [ ] && cfg.autoprimaries != [ ])
        ''
          existing_zones="$(pdnsutil --config-dir=/etc/pdns zone list-all 2>/dev/null || true)"
          ${concatStringsSep "\n" (
            map (zoneName: ''
              if ! printf '%s\n' "$existing_zones" | grep -qxF ${escapeShellArg zoneName}; then
                pdnsutil --config-dir=/etc/pdns zone create-secondary ${escapeShellArg zoneName} ${
                  concatStringsSep " " (map (ap: escapeShellArg ap.ip) cfg.autoprimaries)
                }
              fi
            '') cfg.secondaryZones
          )}
        ''
      }
    '';
  };

  syncScript = pkgs.writeShellApplication {
    name = "pdns-sync";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gawk
      pkgs.gnugrep
      pkgs.gnused
      pkgs.pdns
    ];
    text = ''
      mkdir -p "${zonesStateDir}"

      ${concatStringsSep "\n" (
        mapAttrsToList (
          zoneName: zoneFile:
          let
            hashFile = "${zonesStateDir}/${zoneName}.sha256";
            serialFile = "${zonesStateDir}/${zoneName}.serial";
          in
          ''
            desired_hash="$(sha256sum "${zoneFile}" | awk '{print $1}')"
            current_hash="$(cat "${hashFile}" 2>/dev/null || true)"
            zone_exists=0
            if pdnsutil --config-dir=/etc/pdns zone list-all 2>/dev/null | grep -qxF ${escapeShellArg zoneName}; then
              zone_exists=1
            fi

            if [ "$desired_hash" != "$current_hash" ] || [ "$zone_exists" -eq 0 ]; then
              prev_serial="$(cat "${serialFile}" 2>/dev/null || echo 0)"
              base_serial="$(date +%Y%m%d)01"
              if [ "$base_serial" -le "$prev_serial" ]; then
                new_serial=$((prev_serial + 1))
              else
                new_serial="$base_serial"
              fi

              tmp_zone="$(mktemp)"
              trap 'rm -f "$tmp_zone"' EXIT
              sed -E "s/(IN SOA [^ ]+ [^ ]+ \()[0-9]+/\1$new_serial/" "${zoneFile}" > "$tmp_zone"

              pdnsutil --config-dir=/etc/pdns zone load ${escapeShellArg zoneName} "$tmp_zone"
              rm -f "$tmp_zone"
              trap - EXIT

              ${optionalString (cfg.role == "primary") ''
                pdnsutil --config-dir=/etc/pdns zone set-kind ${escapeShellArg zoneName} primary
              ''}
              pdnsutil --config-dir=/etc/pdns zone rectify ${escapeShellArg zoneName}

              printf '%s\n' "$desired_hash" > "${hashFile}"
              printf '%s\n' "$new_serial" > "${serialFile}"

              if [ -S "${socketDir}/pdns.controlsocket" ]; then
                pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" purge || true
                pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" rediscover || true
                ${optionalString (cfg.notifyOnSync && cfg.role == "primary") ''
                  pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" notify ${escapeShellArg zoneName} || true
                ''}
              fi
            fi
          ''
        ) zoneFiles
      )}
    '';
  };
in
{
  options.infra.powerdns = {
    enable = mkEnableOption "PowerDNS authoritative DNS server";

    role = mkOption {
      type = enum [
        "primary"
        "autosecondary"
        "standalone"
      ];
      default = "standalone";
      description = "Replication role of this PowerDNS authoritative server.";
    };

    listenAddresses = mkOption {
      type = listOf str;
      default = [ ];
      example = [
        "10.0.0.1"
        "fd42:42:42::1"
      ];
      description = "IP addresses PowerDNS should listen on (local-address).";
    };

    allowAxfrIps = mkOption {
      type = listOf str;
      default = [
        "127.0.0.0/8"
        "::1"
      ];
      description = "IPs/CIDRs allowed to perform AXFR zone transfers.";
    };

    alsoNotify = mkOption {
      type = listOf str;
      default = [ ];
      description = "IPs to send DNS NOTIFY messages to on zone updates.";
    };

    autoprimaries = mkOption {
      type = listOf (submodule {
        options = {
          ip = mkOption {
            type = str;
            description = "IP address of the autoprimary server.";
          };
          nameserver = mkOption {
            type = str;
            description = "Nameserver hostname (FQDN with trailing dot) of the autoprimary.";
          };
          account = mkOption {
            type = str;
            default = "";
            description = "Optional account name for the autoprimary.";
          };
        };
      });
      default = [ ];
      description = "Autoprimary servers to register when role is autosecondary.";
    };

    zones = mkOption {
      type = attrsOf inputs.dns.lib.types.zone;
      default = { };
      description = "DNS zones to synchronize to the local PowerDNS server, defined using dns.nix.";
    };

    secondaryZones = mkOption {
      type = listOf str;
      default = [ ];
      description = "Zone names to create as secondary zones from the configured autoprimaries when role is autosecondary.";
    };

    notifyOnSync = mkOption {
      type = bool;
      default = true;
      description = "Whether to send DNS NOTIFY after synchronizing zones on a primary.";
    };

    extraConfig = mkOption {
      type = lines;
      default = "";
      description = "Additional configuration lines appended to pdns.conf.";
    };

    zoneFiles = mkOption {
      type = attrsOf path;
      default = zoneFiles;
      description = "Read-only option to introspect generated zone files.";
      readOnly = true;
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = !(cfg.role == "autosecondary" && cfg.secondaryZones != [ ] && cfg.autoprimaries == [ ]);
        message = "infra.powerdns: autoprimaries must be configured when secondaryZones are used with role = \"autosecondary\".";
      }
    ];

    services.powerdns = {
      enable = true;
      extraConfig = ''
        launch=gsqlite3
        gsqlite3-database=${dbPath}
        socket-dir=${socketDir}
        non-local-bind=yes
        ${optionalString (
          cfg.listenAddresses != [ ]
        ) "local-address=${concatStringsSep "," cfg.listenAddresses}"}
        ${optionalString (cfg.role == "primary") ''
          primary=yes
          allow-axfr-ips=${concatStringsSep "," cfg.allowAxfrIps}
          ${optionalString (cfg.alsoNotify != [ ]) "also-notify=${concatStringsSep "," cfg.alsoNotify}"}
        ''}
        ${optionalString (cfg.role == "autosecondary") ''
          secondary=yes
          autosecondary=yes
        ''}
        ${cfg.extraConfig}
      '';
    };

    systemd.services.pdns = {
      restartTriggers = [
        config.environment.etc."pdns".source
        initScript
      ];
      serviceConfig = {
        User = "pdns";
        Group = "pdns";
        StateDirectory = "pdns";
        StateDirectoryMode = "0750";
        RuntimeDirectory = "pdns";
        RuntimeDirectoryMode = "0750";
        ExecStartPre = mkAfter [ (getExe initScript) ];
        AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
        CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
      };
    };

    systemd.services.pdns-sync = mkIf (cfg.zones != { }) {
      description = "Synchronize Nix-managed DNS zones to PowerDNS";
      wantedBy = [ "multi-user.target" ];
      after = [ "pdns.service" ];
      requires = [ "pdns.service" ];
      restartTriggers = mapAttrsToList (_: z: z) zoneFiles;
      serviceConfig = {
        Type = "oneshot";
        User = "pdns";
        Group = "pdns";
        StateDirectory = "pdns";
        StateDirectoryMode = "0750";
        ExecStart = getExe syncScript;
      };
    };

    infra.backup.jobs.state.paths = [ stateDir ];
  };
}
