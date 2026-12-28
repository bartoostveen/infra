{
  config,
  inputs,
  inputs',
  ...
}:

let
  zones = [
    "bartoostveen.nl"
    "boostveen.nl"
    "vitune.app"
    "omeduostuurcentenneef.nl"
    "popkoorklankkleur.nl"
  ];

  # Cloudflare (1.1.1.1) returns RFC 8482 minimal responses for ANY, so query each RR type explicitly.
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
      patches = [ ./0001-feat-support-multiple-queries-at-once.patch ];
    };
    listenAddress = "0.0.0.0";
    settings.modules = {
      cloudflare = {
        protocol = "udp";
        server = "1.1.1.1";
        edns_do = true;
      };
      powerdns = {
        protocol = "udp";
        server = powerdnsAddr;
        recursion_desired = false;
        edns_do = true;
      };
    };
  };

  infra.extraScrapeConfigs = {
    dns-exporter-cloudflare = {
      port = config.services.dns-exporter.port;
      metrics_path = "/query";
      params = {
        module = [ "cloudflare" ];
        query_name = zones;
        query_type = rrTypes;
      };
    };
    dns-exporter-powerdns = {
      port = config.services.dns-exporter.port;
      metrics_path = "/query";
      params = {
        module = [ "powerdns" ];
        query_name = zones;
        query_type = rrTypes;
      };
    };
  };
}
