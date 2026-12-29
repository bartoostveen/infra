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
    attrNames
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
    optionals
    types
    unique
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

  dnssecNsec3Params = "1 0 0 -";
  dnssecZones = attrNames cfg.zones;

  flushUnboundCache =
    zone:
    let
      unboundControlSocket = config.services.unbound.localControlSocketPath;
    in
    optionalString
      (config.services.unbound.enable && unboundControlSocket != null)
      ''
        if [ -S ${escapeShellArg unboundControlSocket} ]; then
          unbound-control -c /etc/unbound/unbound.conf flush_zone ${zone} || true
        fi
      '';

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
                  concatStringsSep " " (map escapeShellArg (unique (map (ap: ap.ip) cfg.autoprimaries)))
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
      config.services.unbound.package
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
              live_serial="$(pdnsutil --config-dir=/etc/pdns zone list ${escapeShellArg zoneName} 2>/dev/null | awk '$4 == "SOA" { print $7; exit }' || true)"
              if [[ "$live_serial" =~ ^[0-9]+$ ]] && [ "$live_serial" -gt "$prev_serial" ]; then
                prev_serial="$live_serial"
              fi
              base_serial="$(date +%Y%m%d)01"
              if [ "$base_serial" -le "$prev_serial" ]; then
                new_serial=$((prev_serial + 1))
              else
                new_serial="$base_serial"
              fi

              echo "Previous serial was $prev_serial, live serial was $live_serial, new serial will be $new_serial"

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

              ${flushUnboundCache (escapeShellArg zoneName)}
            fi
          ''
        ) zoneFiles
      )}
    '';
  };

  dnssecScript = pkgs.writeShellApplication {
    name = "pdns-dnssec";
    runtimeInputs = [
      config.services.unbound.package
      pkgs.coreutils
      pkgs.gawk
      pkgs.gnused
      pkgs.pdns
    ];
    text = ''
      zones=(${concatStringsSep " " (map escapeShellArg dnssecZones)})

      for zone in "''${zones[@]}"; do
        echo "Checking DNSSEC for $zone"
        if ! zone_show="$(pdnsutil --config-dir=/etc/pdns zone show "$zone" 2>/dev/null)"; then
          echo "error: unable to read zone '$zone'" >&2
          exit 1
        fi

        changed=0

        secured="$(printf '%s\n' "$zone_show" | awk '/^ID = / && $17 == "Active" { found = 1 } END { print found + 0 }')"
        if [ "$secured" -eq 0 ]; then
          echo "Securing zone $zone"
          pdnsutil --config-dir=/etc/pdns zone secure "$zone"
          changed=1
        fi

        current_nsec3="$(pdnsutil --config-dir=/etc/pdns metadata get "$zone" NSEC3PARAM 2>/dev/null | sed -n 's/^NSEC3PARAM = //p' | head -n 1 || true)"
        if [ "$current_nsec3" != ${escapeShellArg dnssecNsec3Params} ]; then
          echo "Enabling NSEC3 for zone $zone"
          pdnsutil --config-dir=/etc/pdns zone set-nsec3 "$zone" ${escapeShellArg dnssecNsec3Params}
          changed=1
        fi

        if [ "$changed" -eq 1 ]; then
          pdnsutil --config-dir=/etc/pdns zone increase-serial "$zone"
          pdnsutil --config-dir=/etc/pdns zone rectify "$zone"

          if [ -S "${socketDir}/pdns.controlsocket" ]; then
            pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" purge || true
            pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" rediscover || true
            pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" notify "$zone" || true
          fi

          ${flushUnboundCache ''"$zone"''}

          pdnsutil --config-dir=/etc/pdns zone show "$zone"
        fi
      done
    '';
  };

  rolloverScript = pkgs.writeShellApplication {
    name = "pdns-rollover";
    runtimeInputs = [
      config.services.unbound.package
      pkgs.coreutils
      pkgs.gawk
      pkgs.pdns
    ];
    text = ''
      usage() {
        cat >&2 <<'EOF'
      Usage: pdns-rollover <zone> <zsk|ksk> <prepare|activate|finish>

      Staged DNSSEC key rollover for a PowerDNS zone.

      ZSK rollover:
        prepare   Add an inactive, published ZSK with the active ZSK's algorithm.
                  Wait for the DNSKEY TTL to expire everywhere before activating.
        activate  Activate the prepared ZSK and deactivate the old ZSK.
                  Wait for the DNSKEY and signature TTLs before finishing.
        finish    Remove the deactivated old ZSK.

      KSK rollover:
        prepare   Add an active, published KSK with the active KSK's algorithm
                  and print the new DS records. Publish the new DS in the parent
                  zone, wait for it to propagate, and remove the old DS before
                  finishing.
        finish    Keep the newest active KSK and remove all older KSKs. Only do
                  this after the new DS is live everywhere and the old DS is gone.
      EOF
      }

      if [ "$#" -ne 3 ]; then
        usage
        exit 2
      fi

      zone="$1"
      key_type="$2"
      phase="$3"

      if [ -z "$zone" ]; then
        echo "error: zone must not be empty" >&2
        exit 2
      fi

      case "$key_type" in
        zsk|ksk) ;;
        *)
          echo "error: key type must be 'zsk' or 'ksk'" >&2
          usage
          exit 2
          ;;
      esac

      case "$phase" in
        prepare|activate|finish) ;;
        *)
          echo "error: phase must be 'prepare', 'activate' or 'finish'" >&2
          usage
          exit 2
          ;;
      esac

      if [ "$key_type" = "ksk" ] && [ "$phase" = "activate" ]; then
        echo "error: a prepared KSK is already active; 'activate' is only for ZSK rollovers" >&2
        exit 2
      fi

      refresh_zone() {
        if ! zone_show="$(pdnsutil --config-dir=/etc/pdns zone show "$zone")"; then
          echo "error: unable to read zone '$zone'" >&2
          exit 1
        fi

        keys="$(printf '%s\n' "$zone_show" | awk '
          /^ID = / {
            type = tolower($4)
            gsub(/[(),]/, "", type)
            active = ($17 == "Active") ? "active" : "inactive"
            published = ($18 == "Published") ? "published" : "unpublished"
            printf "%s %s %s %s %s\n", $3, type, active, published, $20
          }
        ')"
      }

      count_keys() {
        printf '%s\n' "$keys" | awk -v type="$1" -v state="$2" -v pub="$3" '
          NF >= 5 && $2 == type && (state == "any" || $3 == state) && (pub == "any" || $4 == pub) { count++ }
          END { print count + 0 }
        '
      }

      active_key_field() {
        printf '%s\n' "$keys" | awk -v type="$1" -v field="$2" '
          $2 == type && $3 == "active" { print $field; exit }
        '
      }

      reload_zone() {
        pdnsutil --config-dir=/etc/pdns zone increase-serial "$zone"
        pdnsutil --config-dir=/etc/pdns zone rectify "$zone"

        if [ -S "${socketDir}/pdns.controlsocket" ]; then
          pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" purge || true
          pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" rediscover || true
          pdns_control --config-dir=/etc/pdns --socket-dir="${socketDir}" notify "$zone" || true
        fi

        ${flushUnboundCache ''"$zone"''}

        refresh_zone
        printf '%s\n' "$zone_show"
      }

      refresh_zone

      if [ "$key_type" = "zsk" ] && [ "$phase" = "prepare" ]; then
        if [ "$(count_keys zsk any any)" -ne 1 ] || [ "$(count_keys zsk active any)" -ne 1 ]; then
          echo "error: ZSK prepare requires exactly one existing active ZSK; found $(count_keys zsk any any) ZSK(s)" >&2
          exit 1
        fi

        algo="$(active_key_field zsk 5)"
        new_id="$(pdnsutil --config-dir=/etc/pdns zone add-key "$zone" zsk inactive published "$algo")"
        if ! [[ "$new_id" =~ ^[0-9]+$ ]]; then
          echo "error: unexpected key ID from pdnsutil: '$new_id'" >&2
          exit 1
        fi

        echo "Prepared inactive ZSK $new_id with algorithm $algo"
        reload_zone
        echo "Wait for the DNSKEY TTL before running: pdns-rollover $zone zsk activate"

      elif [ "$key_type" = "zsk" ] && [ "$phase" = "activate" ]; then
        if [ "$(count_keys zsk any any)" -ne 2 ] \
          || [ "$(count_keys zsk active any)" -ne 1 ] \
          || [ "$(count_keys zsk inactive published)" -ne 1 ]; then
          echo "error: ZSK activate requires one active ZSK and one inactive, published ZSK" >&2
          exit 1
        fi

        old_id="$(printf '%s\n' "$keys" | awk '$2 == "zsk" && $3 == "active" { print $1; exit }')"
        new_id="$(printf '%s\n' "$keys" | awk '$2 == "zsk" && $3 == "inactive" { print $1; exit }')"

        echo "Activating ZSK $new_id and deactivating old ZSK $old_id"
        pdnsutil --config-dir=/etc/pdns zone activate-key "$zone" "$new_id"
        pdnsutil --config-dir=/etc/pdns zone deactivate-key "$zone" "$old_id"
        reload_zone
        echo "Wait for the old signatures to expire, then run: pdns-rollover $zone zsk finish"

      elif [ "$key_type" = "zsk" ] && [ "$phase" = "finish" ]; then
        if [ "$(count_keys zsk active any)" -ne 1 ] \
          || [ "$(count_keys zsk active published)" -ne 1 ] \
          || [ "$(count_keys zsk inactive any)" -lt 1 ]; then
          echo "error: ZSK finish requires one active, published ZSK and at least one inactive ZSK" >&2
          exit 1
        fi

        removed=0
        while IFS= read -r old_id; do
          if [ -n "$old_id" ]; then
            echo "Removing inactive ZSK $old_id"
            pdnsutil --config-dir=/etc/pdns zone remove-key "$zone" "$old_id"
            removed=1
          fi
        done < <(printf '%s\n' "$keys" | awk '$2 == "zsk" && $3 == "inactive" { print $1 }')

        if [ "$removed" -eq 0 ]; then
          echo "error: no inactive ZSK found to remove" >&2
          exit 1
        fi

        reload_zone

      elif [ "$key_type" = "ksk" ] && [ "$phase" = "prepare" ]; then
        if [ "$(count_keys ksk any any)" -ne 1 ] || [ "$(count_keys ksk active published)" -ne 1 ]; then
          echo "error: KSK prepare requires exactly one existing active, published KSK; found $(count_keys ksk any any) KSK(s)" >&2
          exit 1
        fi

        algo="$(active_key_field ksk 5)"
        new_id="$(pdnsutil --config-dir=/etc/pdns zone add-key "$zone" ksk active published "$algo")"
        if ! [[ "$new_id" =~ ^[0-9]+$ ]]; then
          echo "error: unexpected key ID from pdnsutil: '$new_id'" >&2
          exit 1
        fi

        echo "Prepared active KSK $new_id with algorithm $algo"
        reload_zone

        new_tag="$(printf '%s\n' "$zone_show" | awk -v id="$new_id" '
          $1 == "ID" && $3 == id {
            for (i = 1; i <= NF; i++) {
              if ($i == "tag") {
                tag = $(i + 2)
                gsub(/,/, "", tag)
                print tag
                exit
              }
            }
          }
        ')"
        echo "New KSK $new_id has key tag $new_tag; publish its DS record(s) above in the parent zone"
        echo "Wait for the new DS to propagate and the old DS to be removed, then run: pdns-rollover $zone ksk finish"

      elif [ "$key_type" = "ksk" ] && [ "$phase" = "finish" ]; then
        if [ "$(count_keys ksk any any)" -lt 2 ]; then
          echo "error: KSK finish requires at least two KSKs; run 'pdns-rollover $zone ksk prepare' first" >&2
          exit 1
        fi

        newest_id="$(printf '%s\n' "$keys" | awk '
          $2 == "ksk" {
            id = $1 + 0
            if (id > max) {
              max = id
              newest = $1
            }
          }
          END { if (newest != "") print newest }
        ')"
        newest_state="$(printf '%s\n' "$keys" | awk -v keep="$newest_id" '
          $1 == keep && $2 == "ksk" { print $3 " " $4; exit }
        ')"

        if [ "$newest_state" != "active published" ]; then
          echo "error: newest KSK $newest_id is not active and published ($newest_state)" >&2
          exit 1
        fi

        removed=0
        while IFS= read -r old_id; do
          if [ -n "$old_id" ]; then
            echo "Removing old KSK $old_id (keeping KSK $newest_id)"
            pdnsutil --config-dir=/etc/pdns zone remove-key "$zone" "$old_id"
            removed=1
          fi
        done < <(printf '%s\n' "$keys" | awk -v keep="$newest_id" '$2 == "ksk" && $1 != keep { print $1 }')

        if [ "$removed" -eq 0 ]; then
          echo "error: no old KSK found to remove" >&2
          exit 1
        fi

        reload_zone
      fi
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
        gsqlite3-dnssec=yes
        default-ksk-algorithm=ecdsa256
        default-zsk-algorithm=ecdsa256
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
      }
      // lib.optionalAttrs config.services.unbound.enable {
        SupplementaryGroups = [ "unbound" ];
      };
    };

    systemd.services.pdns-dnssec = mkIf (cfg.role == "primary" && dnssecZones != [ ]) {
      description = "Secure (only Nix-managed) DNS zones with DNSSEC and NSEC3";
      wantedBy = [ "multi-user.target" ];
      after = [ "pdns-sync.service" ];
      requires = [ "pdns-sync.service" ];
      restartTriggers = mapAttrsToList (_: z: z) zoneFiles ++ [ dnssecScript ];
      serviceConfig = {
        Type = "oneshot";
        User = "pdns";
        Group = "pdns";
        StateDirectory = "pdns";
        StateDirectoryMode = "0750";
        ExecStart = getExe dnssecScript;
      }
      // lib.optionalAttrs config.services.unbound.enable {
        SupplementaryGroups = [ "unbound" ];
      };
    };

    environment.systemPackages = [
      pkgs.pdns
    ]
    ++ optionals (cfg.role == "primary") [
      rolloverScript
      dnssecScript
    ];

    infra.backup.jobs.state.paths = [ stateDir ];
  };
}
