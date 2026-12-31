{
  inputs,
  config,
  lib,
  pkgs,
  flakeRoot,
  ...
}:

let
  inherit (lib)
    mkForce
    listToAttrs
    nameValuePair
    ;

  fqdn = "bartoostveen.nl";
  domain = "hydra.${fqdn}";

  machines = [
    "bart-pc"
  ];
in
{
  imports = [
    ../monitoring.nix
    ./common.nix
    inputs.hydra.nixosModules.web-app
    inputs.hydra.nixosModules.evaluator
    inputs.hydra.nixosModules.queue-runner
  ];

  services.hydra-dev = {
    enable = true;
    listenHost = "0.0.0.0";
    settings = {
      base_uri = "https://${domain}";

      max_concurrent_evals = 1;
      max_db_connections = 350;

      evaluator_workers = 2;
      evaluator_max_memory_size = 4096;

      upload_logs_to_binary_cache = false;
      allow_import_from_derivation = true;

      dynamicruncommand.enable = 1;
      queue_runner_endpoint = "http://${config.services.hydra-queue-runner-dev.rest.address}:${toString config.services.hydra-queue-runner-dev.rest.port}";
      hydra_notify.prometheus.listen_address = "0.0.0.0";
      use-substitutes = true;
      notification-sender = "hydra@${fqdn}";
    };
  };

  services.hydra-queue-runner-dev = {
    enable = true;
    package = mkForce inputs.hydra.packages.${pkgs.stdenv.hostPlatform.system}.hydra-queue-runner;
    grpc.address = "0.0.0.0";
    settings = {
      machineFreeFn = "DynamicWithMaxJobLimit";
      stepSortFn = "WithCriticalPath";
      tokenPaths = map (machine: config.sops.secrets."${machine}-queue-runner-token".path) machines;
      useSubstitutes = true;
    };
  };

  # Because hydra-queue-runner refuses to listen on ipv4 for some reason
  systemd.sockets.hydra-queue-runner-dev-ipv4-proxy = {
    description = "hydra-queue-runner IPv4 proxy socket";
    wantedBy = [ "sockets.target" ];
    socketConfig = {
      ListenStream = "0.0.0.0:${toString config.services.hydra-queue-runner-dev.rest.port}";
      NoDelay = true;
    };
  };
  systemd.services.hydra-queue-runner-dev-ipv4-proxy = {
    description = "hydra-queue-runner IPv4 proxy service";
    requires = [ "hydra-queue-runner-dev-ipv4-proxy.socket" ];
    serviceConfig =
      let
        originalAddr = "::1:${toString config.services.hydra-queue-runner-dev.rest.port}";
      in
      {
        ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd ${originalAddr}";
        Type = "notify";
        DynamicUser = true;
        PrivateNetwork = false;
      };
  };

  sops.secrets = listToAttrs (
    map (
      machine:
      nameValuePair "${machine}-queue-runner-token" {
        sopsFile = /${flakeRoot}/secrets/hydra/${machine}-queue-runner-token.secret;
        owner = "hydra-queue-runner";
        group = "hydra";
        format = "binary";
        mode = "0400";
        restartUnits = [ "hydra-queue-runner-dev.service" ];
      }
    ) machines
  );

  systemd.services.hydra-notify.enable = mkForce false;

  infra.extraScrapeConfigs = {
    hydra = {
      port = config.services.hydra-dev.port;
      metrics_path = "/prometheus";
    };
    hydra-queue-runner = { inherit (config.services.hydra-queue-runner-dev.rest) port; };
  };
}
