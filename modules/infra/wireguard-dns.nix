{
  config,
  lib,
  inputs,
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
    removePrefix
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

  entriesForInterface =
    iface:
    let
      hostsWithIface =
        inputs.self.nixosConfigurations
        |> builtins.attrNames
        |> builtins.filter (
          name: inputs.self.nixosConfigurations.${name}.config.networking.wireguard.interfaces ? ${iface}
        );
    in
    builtins.concatMap (
      name:
      let
        wgIface = inputs.self.nixosConfigurations.${name}.config.networking.wireguard.interfaces.${iface};
        localEntry = {
          inherit name;
          value = extractRecords wgIface.ips;
        };
        peerEntries =
          wgIface.peers
          |> builtins.filter (peer: peer.name != null)
          |> map (peer: {
            inherit (peer) name;
            value = extractRecords peer.allowedIPs;
          });
      in
      [ localEntry ] ++ peerEntries
    ) hostsWithIface;

  zoneForInterface =
    iface:
    let
      domain = removePrefix "wg-" iface;
    in
    {
      name = domain;
      value = {
        SOA = {
          nameServer = "${cfg.primary}.${cfg.domain}.";
          inherit (cfg) adminEmail;
          serial = 1;
        };
        NS = map (ns: "${ns}.${cfg.domain}.") cfg.nameservers;
        subdomains = builtins.listToAttrs (entriesForInterface iface);
      };
    };

  mkPtrZone =
    {
      ip,
      fqdn,
    }:
    let
      revName =
        if hasInfix ":" ip then
          inputs.dns.lib.mkIPv6ReverseRecord ip
        else
          inputs.dns.lib.mkIPv4ReverseRecord ip;
    in
    {
      name = revName;
      value = {
        SOA = {
          nameServer = "${cfg.primary}.${cfg.domain}.";
          inherit (cfg) adminEmail;
          serial = 1;
        };
        NS = map (ns: "${ns}.${cfg.domain}.") cfg.nameservers;
        PTR = [
          {
            ptrdname = "${fqdn}.";
            inherit (cfg) ttl;
          }
        ];
      };
    };

  ptrZonesForInterface =
    iface:
    let
      domain = removePrefix "wg-" iface;
      entries = entriesForInterface iface;
    in
    builtins.concatMap (
      entry:
      let
        fqdn = "${entry.name}.${domain}";
        v4s = map (r: r.address) (entry.value.A or [ ]);
        v6s = map (r: r.address) (entry.value.AAAA or [ ]);
      in
      map (ip: mkPtrZone { inherit ip fqdn; }) (v4s ++ v6s)
    ) entries;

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
in
{
  options.infra.wireguardDns = {
    enable = mkEnableOption "Synchronize WireGuard interface peers to PowerDNS";

    interfaces = mkOption {
      type = listOf str;
      default = [ (config.infra.wireguard.interface or "wg-infra") ];
      description = "WireGuard interfaces in networking.wireguard.interfaces to read hosts and peers from.";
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
    infra.powerdns.zones = builtins.listToAttrs (
      map zoneForInterface cfg.interfaces ++ builtins.concatMap ptrZonesForInterface cfg.interfaces
    );
  };
}
