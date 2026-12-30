{
  config,
  inputs,
  lib,
  wireguard,
  flakeRoot,
  ...
}:

let
  inherit (builtins)
    attrNames
    elem
    filter
    readFile
    ;

  inherit (lib)
    mkBefore
    mkForce
    trim
    ;

  harmoniaPort = 5001;
  harmoniaPublicKey = trim (readFile /${flakeRoot}/secrets/harmonia/signing-key.pub);
  harmoniaUpstreamExclude = [ "bart-laptop-new" ];

  harmoniaHosts = filter (
    name: !(elem name harmoniaUpstreamExclude) && inputs.self.nixosConfigurations ? ${name}
  ) (attrNames wireguard.nodes);

  ncroPort = 8080;
  ncroLocalListen = "127.0.0.1:${toString ncroPort}";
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
  };

  infra.extraScrapeConfigs.ncro.port = ncroPort;
}
