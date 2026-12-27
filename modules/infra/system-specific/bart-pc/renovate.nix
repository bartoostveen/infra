{
  config,
  lib,
  pkgs,
  inputs,
  flakeRoot,
  ...
}:

let
  inherit (lib) mkForce getExe';

  forgeUrl = inputs.self.nixosConfigurations.sentinel.config.services.forgejo.settings.server.DOMAIN;
in
{
  services.renovate = {
    enable = true;
    schedule = "*:0/15"; # every 15 minutes
    validateSettings = mkForce true;
    credentials = {
      RENOVATE_TOKEN = config.sops.secrets.renovate-access-token.path;
      RENOVATE_GIT_PRIVATE_KEY = config.sops.secrets.renovate-gpg-private.path;
      RENOVATE_GITHUB_COM_TOKEN = config.sops.secrets.renovate-github-pat.path;
    };
    settings = {
      endpoint = "https://${forgeUrl}/";
      gitAuthor = "Renovate <renovate@bartoostveen.nl>";
      platform = "forgejo";
      onboarding = true;
      requireConfig = "optional";

      autodiscover = true;
      autodiscoverFilter = [ "bart/*" ];

      prHourlyLimit = 50;
      lockFileMaintenance.enabled = true;
      minimumReleaseAge = "7 days";

      cacheTtlOverride.datasource-forgejo-tags = 0;

      packageRules = [
        {
          matchManagers = [ "github-actions" ];
          overrideDatasource = "forgejo-tags";
        }
        {
          matchManagers = [ "github-actions" ];
          matchPackageNames = [
            "actions/setup-home"
            "actions/fj-nix-auto-review"
          ];
          overrideDatasource = "forgejo-tags";
          automerge = true;
          minimumReleaseAge = "1 second";
        }
        {
          matchDatasources = [ "forgejo-tags" ];
          registryUrls = [ "https://${forgeUrl}" ];
        }
      ];
    };
    runtimePackages = [
      pkgs.bash
      pkgs.cargo
      pkgs.nix
      pkgs.git
      pkgs.gnupg
      pkgs.nodejs
      pkgs.bun
      pkgs.pnpm
      pkgs.go
      pkgs.phpPackages.composer
      pkgs.gradle
      pkgs.openjdk25_headless
      pkgs.python314
      pkgs.uv
    ];
  };

  systemd.services.renovate.serviceConfig.BindReadOnlyPaths = [
    "${getExe' pkgs.bash "sh"}:/bin/sh"
    "${getExe' pkgs.coreutils "env"}:/usr/bin/env"
  ];

  users.users.renovate = {
    isSystemUser = true;
    group = "renovate";
  };
  users.groups.renovate = { };

  sops.secrets.renovate-access-token = {
    format = "binary";
    owner = "renovate";
    group = "renovate";
    mode = "0400";
    sopsFile = /${flakeRoot}/secrets/renovate/renovate-access-token.bart-pc.secret;
    restartUnits = [ "renovate.service" ];
  };

  sops.secrets.renovate-gpg-private = {
    format = "binary";
    owner = "renovate";
    group = "renovate";
    mode = "0400";
    sopsFile = /${flakeRoot}/secrets/renovate/renovate-gpg-private.bart-pc.secret;
    restartUnits = [ "renovate.service" ];
  };

  sops.secrets.renovate-github-pat = {
    format = "binary";
    owner = "renovate";
    group = "renovate";
    mode = "0400";
    sopsFile = /${flakeRoot}/secrets/renovate/renovate-github-pat.bart-pc.secret;
    restartUnits = [ "renovate.service" ];
  };
}
