{
  config,
  lib,
  wireguard,
  ...
}:

let
  inherit (lib)
    # keep-sorted start
    concatMapAttrs
    concatStringsSep
    listToAttrs
    mkIf
    nameValuePair
    # keep-sorted end
    ;

  inherit (wireguard) nodes;

  interfaces = config.networking.wireguard.interfaces;
in
{
  infra.autokuma.instances.local = mkIf (interfaces != { }) {
    tags.wireguard = {
      name = "Wireguard";
      color = "#88171a";
    };
    monitors = concatMapAttrs (
      interface: cfg:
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
          nameValuePair "wireguard-${interface}-${peer.name}" {
            type = "ping";
            name = "${peer.name}@${interface} - Wireguard ping (${
              concatStringsSep ", " nodes.${peer.name}.ips
            })";
            description = "Managed by AutoKuma";
            timeout = 20;
            interval = 10;
            retry_interval = 10;
            max_retries = 1;
            packet_size = 56;
            notification_name_list = [ "autokuma-matrix" ];
            hostname = wireguard.primaryIpOf peer.name;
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
        ) cfg.peers
        |> listToAttrs
      )
    ) interfaces;
  };
}
