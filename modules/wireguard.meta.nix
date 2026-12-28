{ lib, ... }:

let
  inherit (lib)
    splitString
    ;
  first = list: builtins.elemAt list 0;

  listenPort = 51820;
  connectivity = import ./connectivity.meta.nix { inherit lib; };

  endpointFor = hostname: "${connectivity.ipsFor hostname |> first}:${toString listenPort}";

  nodes = {
    sentinel = {
      ips = [
        "10.0.0.1/32"
        "fd42:42:42::1/128"
      ];
      allowedIPs = [
        "10.0.0.1/24"
        "fd42:42:42::1/64"
      ];
      endpoint = endpointFor "sentinel";
    };

    bart-laptop-new = {
      ips = [
        "10.0.0.2/32"
        "fd42:42:42::2/128"
      ];
    };

    bart-phone = {
      ips = [
        "10.0.0.3/32"
        "fd42:42:42::3/128"
      ];
    };

    atlas = {
      ips = [
        "10.0.0.4/32"
        "fd42:42:42::4/128"
      ];
    };

    vector = {
      ips = [
        "10.0.0.5/32"
        "fd42:42:42::5/128"
        # Route wg-koen to everyone who peers with vector through wg-infra
        "10.94.8.128/24"
      ];
      endpoint = endpointFor "vector";
    };

    bart-windows-vm = {
      ips = [
        "10.0.0.6/32"
        "fd42:42:42::6/128"
      ];
    };

    bart-pc = {
      ips = [
        "10.0.0.7/32"
        "fd42:42:42::7/128"
      ];
    };

    prism = {
      ips = [
        "10.0.0.8/32"
        "fd42:42:42::8/128"
      ];
      # endpoint = endpointFor "prism";
    };

    beacon = {
      ips = [
        "10.0.0.9/32"
        "fd42:42:42::9/128"
      ];
    };
  };

  primaryIpOf =
    name:
    nodes.${name}.ips
    |> first
    |> splitString "/"
    |> first;
in
{
  inherit
    listenPort
    connectivity
    nodes
    primaryIpOf
    ;
}
