{
  config,
  pkgs,
  inputs,
  lib,
  flakeRoot,
  ...
}:

let
  inherit (lib)
    genAttrs'
    nameValuePair
    ;

  name = "web";
  imageName = "omeduostuurcentenneef-web";
  port = 6969;

  pkg = inputs.omeduostuurcentenneef-web.packages.${pkgs.stdenv.hostPlatform.system}.default;

  dockerImage = pkgs.dockerTools.streamLayeredImage {
    name = imageName;
    tag = pkg.version;
    contents = [
      pkg
      pkgs.cacert
      pkgs.curl
      pkgs.coreutils-full
      pkgs.bashInteractive
    ];
    config = {
      Cmd = [ "/bin/omeduoweb" ];
      Env = [ "NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-bundle.crt" ];
    };
  };

  readmeStatsName = "gh-readme-stats";
  readmeStatsPkg = pkgs.local.github-readme-stats-extended;
  readmeStatsDockerImage = pkgs.dockerTools.streamLayeredImage {
    name = readmeStatsName;
    tag = readmeStatsPkg.version;
    contents = [
      readmeStatsPkg
      pkgs.cacert
    ];
    config = {
      Cmd = [ "/bin/${readmeStatsPkg.meta.mainProgram}" ];
      Env = [ "NODE_EXTRA_CA_CERTS=/etc/ssl/certs/ca-bundle.crt" ];
    };
  };
in
{
  virtualisation.oci-containers.containers.${name} = {
    image = "localhost/${imageName}:${pkg.version}";
    imageStream = dockerImage;
    environment = {
      PORT = toString port;
      GH_README_STATS_ENDPOINT = "http://${readmeStatsName}:9000/api?username=bartoostveen&show_icons=true&theme=gruvbox";
    };
    environmentFiles = [ config.sops.secrets.web-env.path ];
    ports = [ "127.0.0.1:${toString port}:${toString port}" ];
  };

  virtualisation.oci-containers.containers.${readmeStatsName} = {
    image = "localhost/${readmeStatsName}:${readmeStatsPkg.version}";
    imageStream = readmeStatsDockerImage;
    environmentFiles = [ config.sops.secrets.readme-stats-env.path ];
  };

  systemd.services = genAttrs' [ name readmeStatsName ] (
    container:
    nameValuePair "podman-${container}" {
      serviceConfig = {
        Requires = [ "sops-install-secrets.service" ];
        Wants = [ "sops-install-secrets.service" ];
        After = [ "sops-install-secrets.service" ];
      };
    }
  );

  services.nginx.virtualHosts."bartoostveen.nl" = {
    forceSSL = true;
    enableACME = true;
    enableHSTS = true;
    locations."/".proxyPass = "http://localhost:${toString port}";
    locations."/status".return = "302 https://status.bartoostveen.nl";
  };

  sops.secrets.web-env = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/web.env.sentinel.secret;
    restartUnits = [ "podman-${name}.service" ];
  };

  sops.secrets.readme-stats-env = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/readme-stats.env.sentinel.secret;
    restartUnits = [ "podman-${readmeStatsName}.service" ];
  };
}
