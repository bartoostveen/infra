{
  config,
  inputs,
  flakeRoot,
  ...
}:

let
  domain = "paste.boostveen.nl";
in
{
  imports = [ inputs.bart-packages.nixosModules.rustypaste ];

  services.rustypaste = {
    enable = true;
    authTokensFile = config.sops.secrets.rustypaste-auth-tokens.path;
    settings = {
      landing_page.text = "I probably share some files here, how did you get here?";
      server.url = "https://${domain}";
      paste.random_url.type = "alphanumeric";
    };
  };

  services.nginx.virtualHosts.${domain} = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://${config.services.rustypaste.settings.server.address}";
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
  };

  sops.secrets.rustypaste-auth-tokens = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/rustypaste-auth-tokens.vector.secret;
    reloadUnits = [ "rustypaste.service" ];
  };
}
