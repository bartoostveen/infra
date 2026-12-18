{
  config,
  pkgs,
  inputs,
  flakeRoot,
  ...
}:

let
  domain = "maubot.bartoostveen.nl";

  inherit (config.services.maubot.package) plugins;
in
{
  imports = [
    inputs.bart-packages.nixosModules.maubot-exporter
  ];

  services.maubot = {
    enable = true;
    configMutable = false;
    pythonPackages = [
      pkgs.python3Packages.semver
      pkgs.python3Packages.sqlalchemy_1_4
    ];
    plugins = [
      # keep-sorted start
      pkgs.local.maubot-alternatingcaps
      pkgs.local.maubot-forgejo
      plugins.alertbot
      plugins.autoreply
      plugins.choose
      plugins.communitybot
      plugins.dice
      plugins.disruptor
      plugins.echo
      plugins.factorial
      plugins.github
      plugins.gitlab
      plugins.join
      plugins.karma
      plugins.media
      plugins.reactbot
      plugins.reminder
      plugins.rss
      plugins.rsvc
      plugins.sed
      plugins.tex
      plugins.urlpreview
      plugins.wolframalpha
      # keep-sorted end
    ];
    settings = {
      server = {
        hostname = "127.0.0.1";
        public_url = "https://${domain}";
      };
      homeservers.default.url = "https://matrix.bartoostveen.nl";
      admins.bart = "$2b$15$uDScMFzqQJSOfMpveaN.W.vS7x9yNPd4boS4nFZrxqBN6bqZ7cMim";
    };
  };

  services.maubot-exporter = {
    enable = true;
    package = pkgs.local.maubot-exporter;
    port = 25614;
    settings = {
      api.base = "https://${domain}/_matrix/maubot/v1";
      username = "bart";
    };
    environmentFile = config.sops.secrets.maubot-exporter-env.path;
  };

  users.users.maubot-exporter = {
    isSystemUser = true;
    group = "maubot-exporter";
  };
  users.groups.maubot-exporter = { };

  infra.extraScrapeConfigs.maubot.port = config.services.maubot-exporter.port;

  services.nginx.virtualHosts.${domain} = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://${config.services.maubot.settings.server.hostname}:${toString config.services.maubot.settings.server.port}";
      proxyWebsockets = true;
    };
  };

  sops.secrets.maubot-exporter-env = {
    sopsFile = /${flakeRoot}/secrets/maubot-exporter.env.sentinel.secret;
    owner = "maubot-exporter";
    group = "maubot-exporter";
    format = "binary";
    mode = "0440";
    restartUnits = [ "maubot-exporter.service" ];
  };
}
