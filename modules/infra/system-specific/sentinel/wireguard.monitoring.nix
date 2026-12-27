{
  lib,
  inputs,
  ...
}:

let
  inherit (lib)
    # keep-sorted start
    attrValues
    concatMap
    concatMapAttrs
    concatStringsSep
    filter
    filterAttrs
    findFirst
    groupBy
    hasInfix
    head
    listToAttrs
    mapAttrs
    mapAttrsToList
    nameValuePair
    replaceStrings
    splitString
    # keep-sorted end
    ;

  stripCidr = ip: head (splitString "/" ip);
  firstIpv4 =
    ips:
    ips
    |> findFirst (ip: !(hasInfix ":" ip)) (head ips)
    |> stripCidr;

  interfacePeers =
    inputs.self.nixosConfigurations
    |> attrValues
    |> concatMap (
      host:
      mapAttrsToList (interface: cfg: {
        inherit interface;
        peers =
          cfg.peers
          |> filter (
            peer:
            let
              unescapedName = replaceStrings [ "\\x2b" "\\x2f" "\\x3d" ] [ "+" "/" "=" ] peer.name;
            in
            peer.name != peer.publicKey && unescapedName != peer.publicKey && peer.allowedIPs != [ ]
          )
          |> map (peer: {
            inherit (peer) name allowedIPs;
          });
      }) host.config.networking.wireguard.interfaces
    )
    |> groupBy (entry: entry.interface)
    |> mapAttrs (
      _interface: entries:
      entries
      |> concatMap (entry: entry.peers)
      |> map (peer: nameValuePair peer.name peer)
      |> listToAttrs
      |> attrValues
    )
    |> filterAttrs (_interface: peers: peers != [ ]);
in
{
  infra.autokuma.instances.local = {
    tags.wireguard = {
      name = "Wireguard";
      color = "#88171a";
    };
    monitors = concatMapAttrs (
      interface: peers:
      {
        "wireguard-${interface}" = {
          type = "group";
          name = "Wireguard (${interface})";
          description = "All wireguard hosts on ${interface}";
          interval = 20;
          retry_interval = 20;
          tag_names = [
            {
              name = "autokuma";
              value = "Wireguard";
            }
          ];
        };
      }
      // (
        map (
          peer:
          let
            ips = map stripCidr peer.allowedIPs;
          in
          nameValuePair "wireguard-${interface}-${peer.name}" {
            type = "ping";
            name = "${peer.name}@${interface} - Wireguard ping (${concatStringsSep ", " ips})";
            description = "Managed by AutoKuma";
            timeout = 20;
            interval = 10;
            retry_interval = 10;
            max_retries = 1;
            packet_size = 56;
            notification_name_list = [ "autokuma-matrix" ];
            hostname = firstIpv4 peer.allowedIPs;
            tag_names = [
              {
                name = "autokuma";
                value = "Wireguard";
              }
              {
                name = "wireguard";
                value = peer.name;
              }
            ];
            parent_name = "wireguard-${interface}";
          }
        ) peers
        |> listToAttrs
      )
    ) interfacePeers;
  };
}
