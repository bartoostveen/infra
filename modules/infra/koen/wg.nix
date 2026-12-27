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
  networking.firewall = {
    extraCommands = ''
      iptables -I FORWARD -o wg-koen -j DROP
      iptables -I FORWARD -o wg-koen -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
      iptables -I FORWARD -i wg-infra -o wg-koen -d 10.94.8.0/25 -j ACCEPT
      iptables -I FORWARD -i podman0 -o wg-koen -d 10.94.8.0/25 -j ACCEPT
      iptables -t nat -A POSTROUTING -d 10.94.8.0/25 -o wg-koen -j MASQUERADE
    '';
    extraStopCommands = ''
      iptables -D FORWARD -i podman0 -o wg-koen -d 10.94.8.0/25 -j ACCEPT 2>/dev/null || true
      iptables -D FORWARD -i wg-infra -o wg-koen -d 10.94.8.0/25 -j ACCEPT 2>/dev/null || true
      iptables -D FORWARD -o wg-koen -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT 2>/dev/null || true
      iptables -D FORWARD -o wg-koen -j DROP 2>/dev/null || true
      iptables -t nat -D POSTROUTING -d 10.94.8.0/25 -o wg-koen -j MASQUERADE 2>/dev/null || true
    '';
  };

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
