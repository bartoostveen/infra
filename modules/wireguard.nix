{
  config,
  lib,
  wireguard,
  flakeRoot,
  inputs,
  ...
}:

let
  cfg = config.infra.wireguard;

  inherit (lib)
    # keep-sorted start
    attrsToList
    filterAttrs
    flatten
    mapAttrsToList
    mkDefault
    mkEnableOption
    mkForce
    mkIf
    mkOption
    splitString
    types
    # keep-sorted end
    ;

  inherit (types)
    # keep-sorted start
    bool
    listOf
    str
    # keep-sorted end
    ;

  inherit (wireguard) listenPort nodes;

  configs = inputs.self.nixosConfigurations;

  defaultDnsServers =
    filterAttrs (
      name: _:
      let
        c = configs.${name}.config;
      in
      configs ? ${name} && c ? infra && c.infra ? dnsCluster && c.infra.dnsCluster.enable
    ) nodes
    |> mapAttrsToList (_: n: n.ips)
    |> flatten
    |> map (cidr: builtins.head (splitString "/" cidr));

  peersFor =
    hostname:
    attrsToList nodes
    |> builtins.filter (
      { name, value }: name != hostname && (nodes.${hostname} ? endpoint || value ? endpoint)
    )
    |> map (
      { name, value }:
      {
        inherit name;
        publicKey = builtins.readFile ../secrets/wireguard/${name}.public;
        allowedIPs =
          if (value ? allowedIPs && !(nodes.${hostname} ? allowedIPs)) then value.allowedIPs else value.ips;
        endpoint = mkIf (value ? endpoint) value.endpoint;
        persistentKeepalive = 25;
      }
    );

  sopsSecret = "wg-${cfg.host}";
in
{
  options.infra.wireguard = {
    enable = mkEnableOption "WireGuard integration";
    host = mkOption {
      description = "Hostname of this host";
      type = str;
      default = config.networking.hostName;
      defaultText = "networking.hostName";
      example = "foo";
    };
    interface = mkOption {
      description = "Name of the WireGuard interface";
      type = str;
      default = "wg-infra";
      example = "wg0";
    };
    dns = {
      enable = mkOption {
        description = "Whether to configure DNS servers and search domains on the WireGuard networkd unit";
        type = bool;
        default = true;
      };
      servers = mkOption {
        description = "Authoritative DNS servers for the WireGuard interface";
        type = listOf str;
        default = [ ];
      };
      domains = mkOption {
        description = "Search and routing domains for the WireGuard interface";
        type = listOf str;
        default = [ "infra" ];
      };
    };
  };

  config = mkIf cfg.enable {
    infra.wireguard.dns.servers = mkDefault defaultDnsServers;

    networking.firewall = {
      allowedUDPPorts = [ listenPort ];
      trustedInterfaces = [ cfg.interface ];
    };

    networking.wireguard = {
      useNetworkd = mkDefault true;
      interfaces.${cfg.interface} = {
        inherit (nodes.${cfg.host}) ips;
        inherit listenPort;
        privateKeyFile = config.sops.secrets.${sopsSecret}.path;
        peers = peersFor cfg.host;
      };
    };

    sops = {
      useSystemdActivation = mkForce true;
      secrets.${sopsSecret} = {
        format = "binary";
        sopsFile = /${flakeRoot}/secrets/wireguard/private.${cfg.host}.secret;
        restartUnits = mkIf config.networking.wireguard.useNetworkd [ "systemd-networkd.service" ];
      };
    };

    systemd.services.systemd-networkd = mkIf config.networking.wireguard.useNetworkd {
      requires = [ "sops-install-secrets.service" ];
      after = [ "sops-install-secrets.service" ];
    };

    systemd.network.networks."40-${cfg.interface}" =
      mkIf (config.networking.wireguard.useNetworkd && cfg.dns.enable)
        {
          dns = cfg.dns.servers;
          inherit (cfg.dns) domains;
        };
  };
}
