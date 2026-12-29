{
  config,
  inputs,
  inputs',
  lib,
  ...
}:

let
  inherit (lib)
    nameValuePair
    genAttrs'
    ;

  zones = [
    "bartoostveen.nl"
    "boostveen.nl"
    "vitune.app"
    "omeduostuurcentenneef.nl"
    "popkoorklankkleur.nl"
  ];

  # Query each RR type explicitly as some resolvers return minimal responses for ANY
  rrTypes = [
    "A"
    "AAAA"
    "CAA"
    "CNAME"
    "DNSKEY"
    "DS"
    "MX"
    "NS"
    "SOA"
    "SRV"
    "TLSA"
    "TXT"
  ];

  powerdnsAddr = builtins.head config.infra.powerdns.listenAddresses;
in
{
  imports = [
    inputs.bart-packages.nixosModules.dns-exporter
  ];

  services.dns-exporter = {
    enable = true;
    package = inputs'.bart-packages.packages.dns-exporter.overrideAttrs {
      patches = [
        ./0001-feat-support-multiple-queries-at-once.patch
        ./0002-fix-query-success-metric-labels.patch
      ];
    };
    listenAddress = "0.0.0.0";
    settings.modules = {
      unbound = {
        protocol = "udp";
        server = "127.0.0.1";
        family = "ipv4";
        edns_do = true;
      };
      powerdns = {
        protocol = "udp";
        server = powerdnsAddr;
        family = "ipv4";
        recursion_desired = false;
        edns_do = true;
      };
    };
  };

  infra.extraScrapeConfigs = genAttrs' [ "unbound" "powerdns" ] (
    name:
    nameValuePair "dns-exporter-${name}" {
      port = config.services.dns-exporter.port;
      metrics_path = "/query";
      params = {
        module = [ name ];
        query_name = zones;
        query_type = rrTypes;
      };
    }
  );
}
