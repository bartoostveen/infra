{
  config,
  lib,
  wireguard,
  ...
}:

let
  cfg = config.infra.dnsCluster;

  inherit (lib)
    # keep-sorted start
    mkEnableOption
    mkIf
    mkOption
    splitString
    types
    # keep-sorted end
    ;

  inherit (types)
    # keep-sorted start
    enum
    listOf
    str
    # keep-sorted end
    ;

  host = config.infra.wireguard.host;
  otherHosts = builtins.filter (name: name != host) cfg.nameservers;
in
{
  imports = [
    ./powerdns.nix
    ./wireguard-dns.nix
  ];

  options.infra.dnsCluster = {
    enable = mkEnableOption "authoritative DNS cluster node for the WireGuard network";

    role = mkOption {
      type = enum [
        "primary"
        "autosecondary"
      ];
      default = "autosecondary";
      description = "Replication role of this authoritative DNS server.";
    };

    domain = mkOption {
      type = str;
      default = "infra";
      description = "DNS zone name / domain suffix for WireGuard hosts.";
    };

    primary = mkOption {
      type = str;
      default = "sentinel";
      description = "Hostname of the primary authoritative DNS server.";
    };

    nameservers = mkOption {
      type = listOf str;
      default = [
        "sentinel"
        "vector"
        "prism"
      ];
      description = "Hostnames of the authoritative nameservers for the zone.";
    };
  };

  config = mkIf cfg.enable {
    assertions = [
      {
        assertion = config.infra.wireguard.enable;
        message = "infra.dnsCluster requires infra.wireguard.enable = true.";
      }
    ];

    infra.wireguardDns = {
      enable = cfg.role == "primary";
      inherit (cfg)
        domain
        nameservers
        primary
        ;
    };

    infra.powerdns = {
      enable = true;
      inherit (cfg) role;
      listenAddresses = map (cidr: builtins.head (splitString "/" cidr)) wireguard.nodes.${host}.ips;
      allowAxfrIps = mkIf (cfg.role == "primary") (
        [
          "127.0.0.0/8"
          "::1"
        ]
        ++ builtins.concatMap (name: wireguard.nodes.${name}.ips) otherHosts
      );
      alsoNotify = mkIf (cfg.role == "primary") (map wireguard.primaryIpOf otherHosts);
      autoprimaries = mkIf (cfg.role == "autosecondary") [
        {
          ip = wireguard.primaryIpOf cfg.primary;
          nameserver = "${cfg.primary}.${cfg.domain}.";
        }
      ];
      secondaryZones = mkIf (cfg.role == "autosecondary") [ cfg.domain ];
    };
  };
}
