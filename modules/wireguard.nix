{
  config,
  lib,
  wireguard,
  flakeRoot,
  inputs,
  inputs',
  ...
}:

let
  cfg = config.infra.wireguard;

  inherit (builtins)
    # keep-sorted start
    filter
    head
    pathExists
    readFile
    # keep-sorted end
    ;

  inherit (lib)
    # keep-sorted start
    attrsToList
    filterAttrs
    flatten
    listToAttrs
    mapAttrsToList
    mkDefault
    mkEnableOption
    mkForce
    mkIf
    mkOption
    nameValuePair
    splitString
    trim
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
    |> map (cidr: head (splitString "/" cidr));

  pubkeyOf = hostname: readFile /${flakeRoot}/secrets/wireguard/${hostname}.public |> trim;

  peersFor =
    hostname:
    attrsToList nodes
    |> filter ({ name, ... }: name != hostname)
    |> map (
      { name, value }:

      let
        endpoint = if (value ? endpoint) then value.endpoint else null;
        c = configs.${name}.config;

        isReachable = nodes.${hostname} ? endpoint && nodes.${hostname}.endpoint != null;
      in
      {
        inherit name;
        publicKey = pubkeyOf name;
        allowedIPs =
          (
            # Do not add allowed ips if there is no direct way to reach the host, unless wgap will manage the existance of the route
            if
              endpoint == null
              # If we have an endpoint ourselves, we should obviously still allow their IPs to be able to route them
              # TODO: move to module system, so we can get rid of all these attribute existance checks
              && !isReachable
              # In the latter case, wgap should be enabled on both hosts
              && !(
                configs ? ${name}
                && config.services ? wgap
                && c.services ? wgap
                && config.services.wgap.enable
                && c.services.wgap.enable
              )
            then
              [ ]
            else if (value ? allowedIPs && !(nodes.${hostname} ? allowedIPs)) then
              value.allowedIPs
            else
              value.ips
          )
          ++ (
            # Route wg-koen ips through wg-infra, if wg-koen exists, this is nasty, TODO: maybe clean up
            let
              wg = c.networking.wireguard.interfaces;
            in
            if (configs ? ${name} && wg ? wg-koen) then wg.wg-koen.ips else [ ]
          );
        inherit endpoint;
        persistentKeepalive = 25;
      }
    );

  wgapPubkeys =
    nodes
    |> attrsToList
    |> map (
      { name, ... }:
      let
        path = /${flakeRoot}/secrets/wireguard/${name}.wgap.public;
      in
      if pathExists path then nameValuePair (pubkeyOf name) (readFile path |> trim) else null
    )
    |> filter (v: v != null)
    |> listToAttrs;

  sopsSecret = "wg-${cfg.host}";
in
{
  imports = [
    inputs.bart-packages.nixosModules.wgap
  ];

  options.infra.wireguard = {
    enable = mkEnableOption "WireGuard integration";
    wgap = mkEnableOption "wgap peering integration";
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
        default = [
          "infra"
          "koen"
        ];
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
      secrets.wgap-secrets = mkIf cfg.wgap {
        format = "binary";
        sopsFile = /${flakeRoot}/secrets/wireguard/wgap.toml.${cfg.host}.secret;
        reloadUnits = [ "wgap.service" ];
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

    services.wgap = mkIf cfg.wgap {
      enable = true;
      package = inputs'.bart-packages.packages.wgap;
      secretsFile = config.sops.secrets.wgap-secrets.path;
      extraPeeringPubkeys = wgapPubkeys;
      host = {
        enable = true;
        fallback = "remove";
      };
      settings.local = {
        inherit (cfg) interface;
      };
    };
  };
}
