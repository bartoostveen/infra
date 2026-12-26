{
  config,
  lib,
  ...
}:

let
  cfg = config.infra.wireguardDns;

  inherit (lib)
    # keep-sorted start
    hasInfix
    hasSuffix
    mkEnableOption
    mkIf
    mkOption
    optionalAttrs
    removeSuffix
    types
    # keep-sorted end
    ;

  inherit (types)
    # keep-sorted start
    int
    listOf
    str
    # keep-sorted end
    ;

  wgIface = config.networking.wireguard.interfaces.${cfg.interface};
  localHostName = config.infra.wireguard.host or config.networking.hostName;

  stripHostCidr =
    cidr:
    if hasSuffix "/32" cidr then
      removeSuffix "/32" cidr
    else if hasSuffix "/128" cidr then
      removeSuffix "/128" cidr
    else if !(hasInfix "/" cidr) then
      cidr
    else
      null;

  extractRecords =
    ips:
    let
      hostIps = builtins.filter (x: x != null) (map stripHostCidr ips);
      ipv4s = builtins.filter (ip: !(hasInfix ":" ip)) hostIps;
      ipv6s = builtins.filter (ip: hasInfix ":" ip) hostIps;
    in
    optionalAttrs (ipv4s != [ ]) {
      A = map (address: {
        inherit address;
        inherit (cfg) ttl;
      }) ipv4s;
    }
    // optionalAttrs (ipv6s != [ ]) {
      AAAA = map (address: {
        inherit address;
        inherit (cfg) ttl;
      }) ipv6s;
    };

  peerEntries =
    wgIface.peers
    |> builtins.filter (peer: peer.name != null)
    |> map (peer: {
      inherit (peer) name;
      value = extractRecords peer.allowedIPs;
    });

  localEntry = {
    name = localHostName;
    value = extractRecords wgIface.ips;
  };
in
{
  options.infra.wireguardDns = {
    enable = mkEnableOption "Synchronize WireGuard interface peers to PowerDNS";

    interface = mkOption {
      type = str;
      default = config.infra.wireguard.interface or "wg-infra";
      description = "WireGuard interface in networking.wireguard.interfaces to read hosts and peers from.";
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
        # "beacon"
      ];
      description = "Hostnames of authoritative nameservers for the zone.";
    };

    ttl = mkOption {
      type = int;
      default = 300;
      description = "TTL in seconds for generated host records.";
    };

    adminEmail = mkOption {
      type = str;
      default = "hostmaster@bartoostveen.nl";
      description = "SOA admin email address.";
    };
  };

  config = mkIf cfg.enable {
    infra.powerdns.zones.${cfg.domain} = {
      SOA = {
        nameServer = "${cfg.primary}.${cfg.domain}.";
        inherit (cfg) adminEmail;
        serial = 1;
      };
      NS = map (ns: "${ns}.${cfg.domain}.") cfg.nameservers;
      subdomains = builtins.listToAttrs ([ localEntry ] ++ peerEntries);
    };
  };
}
