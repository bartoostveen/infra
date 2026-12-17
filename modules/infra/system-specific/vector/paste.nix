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
    };
  };

  services.nginx.virtualHosts.${domain} = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://unix://${config.services.rustypaste.settings.server.socket}";
      proxyWebsockets = true;
    };
  };

  sops.secrets.rustypaste-auth-tokens = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/rustypaste-auth-tokens.vector.secret;
    reloadUnits = [ "rustypaste.service" ];
  };

  systemd.services.nginx.serviceConfig.SupplementaryGroups = [ "rustypaste" ];

  users.users.rustypaste = {
    isSystemUser = true;
    group = "rustypaste";
  };
  users.groups.rustypaste = { };
}
