{
  config,
  inputs,
  lib,
  pkgs,
  wireguard,
  flakeRoot,
  ...
}:

let
  inherit (builtins)
    # keep-sorted start
    attrNames
    elem
    filter
    readFile
    # keep-sorted end
    ;

  inherit (lib)
    # keep-sorted start
    getExe'
    mkBefore
    mkForce
    mkIf
    optionalAttrs
    trim
    # keep-sorted end
    ;

  harmoniaPort = 48719;
  harmoniaPublicKey = trim (readFile /${flakeRoot}/secrets/harmonia/signing-key.pub);
  harmoniaUpstreamExclude = [ "bart-laptop-new" ];
  harmoniaHosts = filter (
    name: !(elem name harmoniaUpstreamExclude) && inputs.self.nixosConfigurations ? ${name}
  ) (attrNames wireguard.nodes);

  ncroPort = 48720;
  ncroLocalListen = "127.0.0.1:${toString ncroPort}";

  meshEnabled = !(elem config.networking.hostName harmoniaUpstreamExclude);
  meshPort = 48721;
  meshPublicKeyOf = name: trim (readFile /${flakeRoot}/secrets/ncro/mesh-key.${name}.public);
  meshPeers = filter (name: name != config.networking.hostName) harmoniaHosts;
  meshPrivateKey = "/run/credentials/ncro.service/mesh-key";

  # https://github.com/manic-systems/ncro#mesh-mode
  # The ncro service reads its key from LoadCredential, the post-build-hook (that runs as root) reads the decrypted SOPS secret directly instead
  ncroAnnounceConfig = (pkgs.formats.toml { }).generate "ncro-announce.toml" (
    config.services.ncro.settings
    // {
      mesh = config.services.ncro.settings.mesh // {
        private_key = config.sops.secrets.ncro-mesh-key.path;
      };
    }
  );

  ncroPostBuildHook = pkgs.writeShellScript "ncro-post-build-hook" ''
    set -f
    # shellcheck disable=SC2086
    ${getExe' config.services.ncro.package "ncro"} --config ${ncroAnnounceConfig} --announce-built $OUT_PATHS || true
  '';
in
{
  imports = [
    ./monitoring.nix
    inputs.ncro.nixosModules.ncro
  ];

  sops.secrets.harmonia-signing-key = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/harmonia/signing-key.secret;
    restartUnits = [ "harmonia.service" ];
  };

  sops.secrets.ncro-mesh-key = mkIf meshEnabled {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/ncro/mesh-key.${config.networking.hostName}.secret;
    restartUnits = [ "ncro.service" ];
  };

  services.harmonia.cache = {
    enable = true;
    signKeyPaths = [ config.sops.secrets.harmonia-signing-key.path ];
    settings.bind = "${wireguard.primaryIpOf config.networking.hostName}:${toString harmoniaPort}";
  };

  services.ncro = {
    enable = true;
    socketActivation = true;

    settings = {
      server.listen = ncroLocalListen;

      mesh = {
        enabled = meshEnabled;
        bind_addr = "${wireguard.primaryIpOf config.networking.hostName}:${toString meshPort}";
        private_key = meshPrivateKey;
        peers =
          if meshEnabled then
            map (name: {
              addr = "${wireguard.primaryIpOf name}:${toString meshPort}";
              public_key = meshPublicKeyOf name;
            }) meshPeers
          else
            [ ];
      };

      upstreams = [
        {
          url = "https://cache.nixos.org";
          priority = 20;
          public_key = "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=";
        }
        {
          url = "https://nix-community.cachix.org";
          priority = 30;
          public_key = "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=";
          on_unavailable = "skip";
        }
      ]
      ++ map (name: {
        url = "http://${wireguard.primaryIpOf name}:${toString harmoniaPort}";
        priority = 10;
        public_key = harmoniaPublicKey;
        on_unavailable = "skip";
      }) harmoniaHosts;
    };
  };

  systemd.services.ncro.serviceConfig.LoadCredential = mkIf meshEnabled [
    "mesh-key:${config.sops.secrets.ncro-mesh-key.path}"
  ];

  systemd.sockets.harmonia.socketConfig.FreeBind = true;

  systemd.sockets.ncro.socketConfig = {
    ListenStream = mkForce [
      "${wireguard.primaryIpOf config.networking.hostName}:${toString ncroPort}"
      ncroLocalListen
    ];
    FreeBind = true;
  };

  nix.settings = {
    substituters = mkBefore [ "http://${ncroLocalListen}" ];
    trusted-public-keys = [ harmoniaPublicKey ];
  }
  // optionalAttrs meshEnabled {
    post-build-hook = ncroPostBuildHook;
  };

  infra.extraScrapeConfigs.ncro.port = ncroPort;
}
