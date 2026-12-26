{
  options,
  config,
  flakeRoot,
  ...
}:

let
  ip = {
    vector = "10.94.8.128";
    beacon = "10.94.8.129";
  };
in
{
  networking.wireguard = {
    useNetworkd = true;
    interfaces.wg-koen = {
      ips = [
        "${ip.${config.networking.hostName}}/32"
      ];
      listenPort = 51822;
      privateKeyFile = config.sops.secrets.wg-secret-koen.path;
      peers = [
        {
          name = "trekbak";
          publicKey = "Ej7DYCwaF2RM5PuspVTmIXtgvEozgwMapUBfXClVtxE=";
          presharedKeyFile = config.sops.secrets.wg-psk-koen.path;
          allowedIPs = [
            "10.94.8.1/25"
          ];
          endpoint = "46.224.181.108:51822";
          persistentKeepalive = 25;
        }
      ];
    };

    interfaces.wg-infra.ips = config.networking.wireguard.interfaces.wg-koen.ips;
  };

  infra.${if options ? infra.wireguardDns then "wireguardDns" else null}.extraRecords.wg-koen = {
    rammelbak = [ "10.96.4.2" ];
  };

  sops.secrets.wg-secret-koen = {
    sopsFile = /${flakeRoot}/secrets/wireguard/koen/${config.networking.hostName}.secret;
    format = "binary";
    reloadUnits = [ "systemd-networkd.service" ];
  };

  sops.secrets.wg-psk-koen = {
    sopsFile = /${flakeRoot}/secrets/wireguard/koen/psk.secret;
    format = "binary";
    reloadUnits = [ "systemd-networkd.service" ];
  };
}
