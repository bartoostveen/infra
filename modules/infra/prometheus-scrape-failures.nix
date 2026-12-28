{
  lib,
  pkgs,
  config,
  ...
}:

let
  inherit (lib)
    mkDefault
    mkOption
    types
    ;

  inherit (types)
    nullOr
    str
    ;

  inherit (config.services.prometheus.globalConfig)
    scrape_failure_log_file
    ;
in
{
  options.services.prometheus.globalConfig.scrape_failure_log_file = mkOption {
    type = nullOr str;
    default = "";
    description = "File to log Prometheus scrape failures to, in JSON Lines format.";
  };

  config = {
    services.prometheus.globalConfig.scrape_failure_log_file = mkDefault "/var/log/prometheus/scrape-failures.jsonl";

    systemd.services.prometheus.serviceConfig = {
      LogsDirectory = "prometheus";
      LogsDirectoryMode = "0700";
    };

    systemd.services.prometheus-scrape-failures = {
      description = "Forward Prometheus scrape failures to the systemd journal";
      wantedBy = [ "multi-user.target" ];
      after = [ "prometheus.service" ];
      serviceConfig = {
        ExecStart = "${lib.getExe' pkgs.coreutils "tail"} -n 0 -F ${scrape_failure_log_file}";
        User = "prometheus";
        Group = "prometheus";
        SyslogIdentifier = "prometheus-scrape-failure";
        Restart = "always";
        RestartSec = 5;
      };
    };

    services.logrotate.settings.prometheus-scrape-failures = {
      files = scrape_failure_log_file;
      frequency = "daily";
      rotate = 7;
      maxsize = "10M";
      compress = true;
      copytruncate = true;
    };
  };
}
