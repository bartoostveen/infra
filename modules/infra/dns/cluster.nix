{
  config,
  lib,
  inputs,
  connectivity,
  ...
}:

let
  cfg = config.infra.dnsCluster;

  inherit (lib)
    # keep-sorted start
    concatMap
    mkEnableOption
    mkIf
    mkOption
    splitString
    types
    unique
    # keep-sorted end
    ;

  inherit (types)
    # keep-sorted start
    enum
    listOf
    str
    # keep-sorted end
    ;

  host = config.networking.hostName;
  otherHosts = builtins.filter (name: name != host) cfg.nameservers;

  stripCidr = cidr: builtins.head (splitString "/" cidr);
  ipsOf =
    name:
    inputs.self.nixosConfigurations.${name}.config.networking.wireguard.interfaces.${cfg.interface}.ips;
  primaryIpOf = name: stripCidr (builtins.head (ipsOf name));

  primaryZones = inputs.self.nixosConfigurations.${cfg.primary}.config.infra.powerdns.zones;
  primaryNameservers = unique (
    concatMap (zone: map (ns: ns.nsdname) (zone.NS or [ ])) (builtins.attrValues primaryZones)
  );
in
{
  imports = [
    ./powerdns.nix
    ./wireguard.nix
    ./zones.nix
  ];

  options.infra.dnsCluster = {
    enable = mkEnableOption "authoritative DNS cluster node for the WireGuard network";

    role = mkOption {
      type = enum [
        "primary"
        "autosecondary"
      ];
      default = "autosecondary";
      description = "Replication role of this authoritative DNS server.";
    };

    interface = mkOption {
      type = str;
      default = config.infra.wireguard.interface or "wg-infra";
      description = "WireGuard interface name to read host IPs from.";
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
      ];
      description = "Hostnames of the authoritative nameservers for the zone.";
    };
  };

  config = mkIf cfg.enable {
    networking.firewall = {
      allowedTCPPorts = [ 53 ];
      allowedUDPPorts = [ 53 ];
    };

    infra.wireguardDns = {
      enable = cfg.role == "primary";
      inherit (cfg)
        domain
        nameservers
        primary
        ;
    };

    infra.powerdns = {
      enable = true;
      inherit (cfg) role;
      listenAddresses = unique ((map stripCidr (ipsOf host)) ++ connectivity.ipsFor host);
      allowAxfrIps = mkIf (cfg.role == "primary") (
        [
          "127.0.0.0/8"
          "::1"
        ]
        ++ builtins.concatMap ipsOf otherHosts
      );
      alsoNotify = mkIf (cfg.role == "primary") (map primaryIpOf otherHosts);
      autoprimaries = mkIf (cfg.role == "autosecondary") (
        map (nameserver: {
          ip = primaryIpOf cfg.primary;
          inherit nameserver;
        }) primaryNameservers
      );
      secondaryZones = mkIf (cfg.role == "autosecondary") (builtins.attrNames primaryZones);
    };
  };
}
