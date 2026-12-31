{ ... }:

{
  imports = [
    ../../telegraf.nix
  ];

  services.prometheus.exporters = {
    postgres.enable = true;
    systemd.enable = true;
    node.enable = true;
  };
}
