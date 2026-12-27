{
  config,
  inputs,
  lib,
  flakeRoot,
  ...
}:

let
  inherit (lib)
    genAttrs
    genAttrs'
    nameValuePair
    ;

  port = 62012;
  metricsPort = port + 1;

  domain = "pages.bartoostveen.nl";
  preview-domain = "preview.bartoostveen.nl";

  wildcardVHosts = [
    domain
    preview-domain
  ];

  vHosts = wildcardVHosts ++ [
    "search.boostveen.nl"
    "test.search.boostveen.nl"
    "nix-vert.bartoostveen.nl"
    "test.nix-vert.bartoostveen.nl"
    "nix-oci-lock.bartoostveen.nl"
    "test.nix-oci-lock.bartoostveen.nl"
    "build-helm-chart.bartoostveen.nl"
  ];
in
{
  imports = [ inputs.bart-packages.nixosModules.git-pages ];

  services.git-pages = {
    enable = true;
    settings = {
      server = {
        pages = "tcp/127.0.0.1:${toString port}";
        metrics = "tcp/0.0.0.0:${toString metricsPort}";
      };
      wildcard = [
        {
          authorization = "forgejo";
          clone-url = "https://${config.services.forgejo.settings.server.DOMAIN}/<user>/<project>.git";
          inherit domain preview-domain;
          index-repo = "pages";
          index-repo-branch = "main";
          max-preview-lifetime = 7;
        }
      ];
    };
  };

  systemd.services.git-pages.serviceConfig = {
    SystemCallFilter = "~uname:EPERM";
    ProcSubset = "pid";
  };

  security.acme.certs = genAttrs wildcardVHosts (h: {
    domain = "*.${h}";
    extraDomainNames = [ h ];
    dnsProvider = "cloudflare";
    environmentFile = config.sops.secrets.acme-env.path;
    group = "nginx";
  });

  services.nginx.virtualHosts = genAttrs' vHosts (
    h:

    let
      isWildcard = builtins.elem h wildcardVHosts;
    in
    nameValuePair (if isWildcard then "*.${h}" else h) {
      forceSSL = true;
      useACMEHost = if isWildcard then h else null;
      enableACME = !isWildcard;
      locations."/" = {
        proxyPass = "http://localhost:${toString port}";
        extraConfig = ''
          ssi on;
          add_header Accept-Encoding "";
          proxy_pass_header Server;
          proxy_intercept_errors on;
        '';
      };
    }
  );

  infra.extraScrapeConfigs.git-pages.port = metricsPort;
  infra.backup.jobs.state.paths = [ config.services.git-pages.settings.storage.fs.root ];

  sops.secrets.acme-env = {
    sopsFile = /${flakeRoot}/secrets/lego.env.sentinel.secret;
    format = "binary";
    owner = "acme";
    group = "acme";
    mode = "0770";
    restartUnits = map (d: "acme-${d}.service") vHosts;
  };

  users.users.git-pages = {
    group = "git-pages";
    isSystemUser = true;
  };
  users.groups.git-pages = { };
}
