{ ... }:

{
  imports = [
    ../../telegraf.nix
  ];

  services.prometheus.exporters = {
    systemd.enable = true;
    node.enable = true;
  };
}
