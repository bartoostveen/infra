{
  config,
  lib,
  inputs,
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

  host = config.networking.hostName;
  otherHosts = builtins.filter (name: name != host) cfg.nameservers;

  stripCidr = cidr: builtins.head (splitString "/" cidr);
  ipsOf =
    name:
    inputs.self.nixosConfigurations.${name}.config.networking.wireguard.interfaces.${cfg.interface}.ips;
  primaryIpOf = name: stripCidr (builtins.head (ipsOf name));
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

    interface = mkOption {
      type = str;
      default = config.infra.wireguard.interface or "wg-infra";
      description = "WireGuard interface name to read host IPs from.";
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
        assertion = config.networking.wireguard.interfaces ? ${cfg.interface};
        message = "infra.dnsCluster requires networking.wireguard.interfaces.${cfg.interface} to be configured.";
      }
    ];

    infra.wireguardDns = {
      enable = cfg.role == "primary";
      interfaces = [ cfg.interface ];
      inherit (cfg)
        domain
        nameservers
        primary
        ;
    };

    infra.powerdns = {
      enable = true;
      inherit (cfg) role;
      listenAddresses = map stripCidr (ipsOf host);
      allowAxfrIps = mkIf (cfg.role == "primary") (
        [
          "127.0.0.0/8"
          "::1"
        ]
        ++ builtins.concatMap ipsOf otherHosts
      );
      alsoNotify = mkIf (cfg.role == "primary") (map primaryIpOf otherHosts);
      autoprimaries = mkIf (cfg.role == "autosecondary") [
        {
          ip = primaryIpOf cfg.primary;
          nameserver = "${cfg.primary}.${cfg.domain}.";
        }
      ];
      secondaryZones = mkIf (cfg.role == "autosecondary") [ cfg.domain ];
    };
  };
}
