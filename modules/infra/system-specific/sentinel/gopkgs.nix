{
  config,
  pkgs,
  inputs,
  lib,
  ...
}:

let
  gitDomain = config.services.forgejo.settings.server.DOMAIN;
  goDomain = "go.bartoostveen.nl";
  port = 21434;

  inherit (lib)
    nameValuePair
    genAttrs'
    ;
in
{
  imports = [ inputs.bart-packages.nixosModules.timedout-registry ];

  services.timedout-registry = {
    enable = true;
    package = pkgs.local.timedout-registry;
    settings.listen = "127.0.0.1:${toString port}";
    entries = {
      "authentik/onboarding" = {
        import_path = "go.bartoostveen.nl/authentik/onboarding";
        repo_url = "https://${gitDomain}/bart/simple-authentik-user-onboarding";
      };
    }
    //
      genAttrs'
        [
          # keep-sorted start
          "bulkmailer"
          "cpanel-matrix"
          "invoice"
          "meowbot"
          "nix-oci-lock"
          # keep-sorted end
        ]
        (
          mod:
          nameValuePair mod {
            import_path = "${goDomain}/${mod}";
            repo_url = "https://${gitDomain}/bart/${mod}";
          }
        );
  };

  services.nginx.virtualHosts.${goDomain} = {
    enableACME = true;
    forceSSL = true;
    locations."/".proxyPass = "http://127.0.0.1:${toString port}";
  };
}
