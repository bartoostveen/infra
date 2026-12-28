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
in
{
  imports = [
    inputs.bart-packages.nixosModules.dns-exporter
  ];

  services.dns-exporter = {
    enable = true;
    package = inputs'.bart-packages.packages.dns-exporter;
    settings.modules.cloudflare = {
      protocol = "udp";
      server = "1.1.1.1";
      query_type = "ANY";
    };
  };

  infra.extraScrapeConfigs.dns-exporter = {
    port = config.services.dns-exporter.port;
    metrics_path = "/query";
    params = {
      module = [ "cloudflare" ];
      query_name = zones;
    };
  };
}
