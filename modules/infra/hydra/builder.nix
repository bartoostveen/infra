{
  inputs,
  config,
  lib,
  flakeRoot,
  ...
}:

let
  inherit (lib)
    add
    isString
    foldl'
    ;

  inherit (config.hardware.facter) report;
  cores =
    if report == { } || !(report ? hardware) || !(report.hardware ? cpu) then
      4
    else
      report.hardware.cpu |> map (cpu: cpu.cores or 1) |> foldl' add 0;

  max = config.nix.settings.max-jobs;
  maxJobs = if isString max then cores else max;

  cfg = config.services.hydra-queue-runner-dev or { };
in
{
  imports = [
    ./common.nix
    inputs.hydra.nixosModules.builder
  ];

  services.hydra-queue-builder-dev = {
    enable = true;
    queueRunnerAddr =
      if (cfg.enable or false) then
        "http://${cfg.grpc.address}:${toString cfg.grpc.port}"
      else
        "https://queue.hydra.bartoostveen.nl";
    authorizationFile = config.sops.secrets.queue-runner-token.path;
    settings = {
      inherit maxJobs;
      # do not advertise binfmt-emulated platforms from Nix extra-platforms
      systems = [ config.nixpkgs.hostPlatform.system ];
      supportedFeatures = config.nix.settings.system-features;
      useSubstitutes = true;
    };
  };

  sops.secrets.queue-runner-token = {
    sopsFile = /${flakeRoot}/secrets/hydra/${config.networking.hostName}-queue-runner-token.secret;
    format = "binary";
    owner = "hydra-queue-builder";
    group = "hydra";
    mode = "0400";
    restartUnits = [ "hydra-queue-builder-dev.service" ];
  };
}
