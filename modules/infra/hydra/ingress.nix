{
  config,
  inputs,
  pkgs,
  wireguard,
  ...
}:

let
  anubisMetricsPort = 11024;

  runnerIP = wireguard.primaryIpOf "bart-pc";
  runnerCfg = inputs.self.nixosConfigurations.bart-pc;

  hydraPort = runnerCfg.config.services.hydra-dev.port;
  queueRunnerGrpcPort = runnerCfg.config.services.hydra-queue-runner-dev.grpc.port;
in
{
  services.nginx.virtualHosts = {
    "hydra.bartoostveen.nl" = {
      forceSSL = true;
      enableACME = true;
      rateLimit.enable = false;
      connectionLimit.enable = false;
      locations = {
        "/prometheus".extraConfig = "return 404;";
        "/" = {
          proxyPass = "http://unix://${config.services.anubis.instances.hydra.settings.BIND}";
          proxyWebsockets = true;
          extraConfig = ''
            client_max_body_size 0;
            proxy_buffering off;
            proxy_request_buffering off;
            proxy_buffers 32 8k;
            proxy_buffer_size 16k;
            proxy_busy_buffers_size 24k;
          '';
        };
        "=/robots.txt".alias = pkgs.writeText "hydra.bartoostveen.nl-robots.txt" ''
          User-agent: *
          Disallow: /
          Allow: /$
        '';
      };
    };
    "queue.hydra.bartoostveen.nl" = {
      forceSSL = true;
      enableACME = true;
      rateLimit.enable = false;
      connectionLimit.enable = false;
      locations = {
        "/metrics".extraConfig = "return 404;";
        "/".extraConfig = ''
          # This is necessary so that grpc connections do not get closed early
          # see https://stackoverflow.com/a/67805465
          client_body_timeout 31536000s;
          client_max_body_size 0;

          grpc_pass grpc://${runnerIP}:${toString queueRunnerGrpcPort};

          grpc_read_timeout 31536000s; # 1 year in seconds
          grpc_send_timeout 31536000s; # 1 year in seconds
          grpc_socket_keepalive on;

          # Builders reuse one long-lived HTTP/2 channel for many RPCs. The
          # default keepalive_requests (1000) makes nginx GOAWAY mid-stream,
          # cancelling in-flight RPCs and aborting builds.
          keepalive_requests 1000000;
          keepalive_timeout 600s;

          grpc_set_header Host $host;
          grpc_set_header X-Real-IP $remote_addr;
          grpc_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
          grpc_set_header X-Forwarded-Proto $scheme;
        '';
      };
    };
  };

  services.anubis.instances.hydra.settings = {
    BIND = "/run/anubis/anubis-hydra/anubis-hydra.sock";
    TARGET = "http://${runnerIP}:${toString hydraPort}";
    METRICS_BIND = "0.0.0.0:${toString anubisMetricsPort}";
    METRICS_BIND_NETWORK = "tcp";
  };

  infra.extraScrapeConfigs.abubis-hydra.port = anubisMetricsPort;
}
