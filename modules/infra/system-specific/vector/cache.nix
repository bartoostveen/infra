{ config, ... }:

{
  services.nginx.virtualHosts."cache.bartoostveen.nl" = {
    enableACME = true;
    forceSSL = true;

    # TODO: look into proper rate limits
    rateLimit.enable = false;
    connectionLimit.enable = false;

    locations = {
      "/metrics".extraConfig = "return 404;";
      "/status".extraConfig = "return 404;";

      "/" = {
        proxyPass = "http://${config.services.ncro.settings.server.listen}";
        extraConfig = ''
          client_max_body_size 0;
          proxy_buffering off;
          proxy_request_buffering off;
          proxy_buffers 32 8k;
          proxy_buffer_size 16k;
          proxy_busy_buffers_size 24k;
        '';
      };
    };
  };
}
