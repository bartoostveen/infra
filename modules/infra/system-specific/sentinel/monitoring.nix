{
  pkgs,
  config,
  inputs,
  lib,
  wireguard,
  flakeRoot,
  ...
}:

let
  grafanaVHost = "grafana.vitune.app";

  inherit (builtins)
    # keep-sorted start
    filter
    tryEval
    # keep-sorted end
    ;

  inherit (lib)
    # keep-sorted start
    attrNames
    concatMap
    filterAttrs
    flip
    genAttrs
    mapAttrsToList
    optionals
    removeSuffix
    # keep-sorted end
    ;

  uptimeKumaMetricsPort = 15108;

  staticConfigsFor =
    {
      host,
      name,
      config' ? inputs.self.nixosConfigurations.${name}.config,
    }:

    let
      hostName = name;
    in
    (
      config'.services.prometheus.exporters
      |> (flip removeAttrs) [ "unifi-poller" ]
      |> filterAttrs (
        _: e:
        let
          evaluated = tryEval e;
        in
        evaluated.success && e ? enable && e.enable
      )
      |> attrNames
      |> map (jobName: {
        job_name = "${hostName}-${jobName}";
        static_configs = [
          {
            targets = [ "${host}:${toString config'.services.prometheus.exporters.${jobName}.port}" ];
            labels = { inherit host; };
          }
        ];
      })
    )
    ++ (optionals config'.services.telegraf.enable [
      {
        job_name = "${hostName}-telegraf";
        static_configs = [
          {
            targets = [ "${host}${config'.services.telegraf.extraConfig.outputs.prometheus_client.listen}" ];
            labels = { inherit host; };
          }
        ];
      }
    ])
    ++ (
      if config' ? infra && config'.infra ? extraScrapeConfigs then
        config'.infra.extraScrapeConfigs
        |> mapAttrsToList (
          name: value:
          (removeAttrs value [ "port" ])
          // {
            job_name = "${hostName}-${name}";
            static_configs = [
              {
                targets = [ "${host}:${toString value.port}" ];
                labels = { inherit host; };
              }
            ];
          }
        )
      else
        [ ]
    );
in
{
  imports = [
    ../../telegraf.nix

    inputs.bart-packages.nixosModules.uptime-kuma-matrix

    ./rules
  ];

  services.grafana = {
    enable = true;
    settings = {
      server = {
        domain = grafanaVHost;
        root_url = "https://${grafanaVHost}";
        protocol = "socket";
      };
      security.secret_key = "$__file{${config.sops.secrets.grafana-secret.path}}";
    };
  };

  services.nginx.virtualHosts.${grafanaVHost} = {
    enableACME = true;
    forceSSL = true;
    locations."/" = {
      proxyPass = "http://unix:${config.services.grafana.settings.server.socket}";
      proxyWebsockets = true;
    };
  };

  systemd.services.nginx.serviceConfig.SupplementaryGroups = [ "grafana" ];

  infra.monitoring.groups.NodeExporter.rules.HostContextSwitchingHigh.enable = false;

  services.prometheus = {
    enable = true;
    checkConfig = "syntax-only";

    listenAddress = "127.0.0.1";
    port = 7070;

    alertmanagers = [
      {
        scheme = "http";
        static_configs = [
          {
            targets =
              inputs.self.nixosConfigurations
              |> filterAttrs (_: c: c.config.services.prometheus.alertmanager.enable)
              |> mapAttrsToList (
                _: c:
                let
                  alertmanager = c.config.services.prometheus.alertmanager;
                in
                "${alertmanager.listenAddress}:${toString alertmanager.port}"
              );
          }
        ];
      }
    ];

    extraFlags = [
      "--web.external-url=https://prometheus.vitune.app/"
    ];

    globalConfig.scrape_interval = "15s";
    retentionTime = "90d";

    exporters = {
      systemd.enable = true;
      postgres.enable = true;
      node.enable = true;
    };

    ruleFiles =
      let
        groups =
          config.infra.monitoring.groups
          |> filterAttrs (_: group: group.enable)
          |> mapAttrsToList (
            name: group:
            (removeAttrs group [
              "enable"
              "name"
            ])
            // {
              inherit name;
              rules =
                group.rules
                |> filterAttrs (_: rule: rule.enable)
                |> mapAttrsToList (
                  name: rule:
                  (removeAttrs rule [
                    "enable"
                    "name"
                  ])
                  // {
                    alert = name;
                  }
                );
            }
          );
      in
      [
        (pkgs.writers.writeJSON "infra.json" { inherit groups; })
      ];

    scrapeConfigs = concatMap (
      name:
      staticConfigsFor {
        inherit name;
        host = wireguard.primaryIpOf name;
      }
    ) (filter (n: inputs.self.nixosConfigurations ? "${n}") (attrNames wireguard.nodes));
  };

  services.nginx.virtualHosts.${config.infra.authentik.domain}.serverAliases = [
    "prometheus.vitune.app"
  ];

  infra.backup.jobs.state = {
    paths = [
      "/var/lib/${config.services.prometheus.stateDir}"
      config.services.grafana.dataDir
      (config.services.uptime-kuma.settings.DATA_DIR |> removeSuffix "/")
    ];
    exclude = [
      "/var/lib/${config.services.prometheus.stateDir}/data/wal"
      "${config.services.grafana.dataDir}/data/log"
      "${config.services.uptime-kuma.settings.DATA_DIR}error.log"
    ];
  };

  sops.secrets.grafana-secret = {
    format = "binary";
    mode = "0600";

    sopsFile = /${flakeRoot}/secrets/grafana.sentinel.secret;
    restartUnits = [ "grafana.service" ];
    owner = "grafana";
    group = "grafana";
  };

  services.uptime-kuma = {
    enable = true;
    settings.HOST = "0.0.0.0";
  };

  services.uptime-kuma-matrix = {
    enable = true;
    package = pkgs.local.uptime-kuma-matrix;
    settings.port = 36999;
  };

  services.anubis.instances.uptime-kuma.settings = {
    BIND = "/run/anubis/anubis-uptime-kuma/anubis-uptime-kuma.sock";
    TARGET = "http://${config.services.uptime-kuma.settings.HOST}:${toString config.services.uptime-kuma.settings.PORT}";
    METRICS_BIND = "0.0.0.0:${toString uptimeKumaMetricsPort}";
    METRICS_BIND_NETWORK = "tcp";
  };

  infra.extraScrapeConfigs.uptime-kuma-anubis.port = uptimeKumaMetricsPort;

  infra.autokuma.instances.local = {
    additionalMonitorFiles = [ config.sops.secrets.autokuma-toostveen.path ];
    tags.toostveen = {
      name = "toostveen";
      color = "#ff9900";
    };
    monitors = {
      toostveen-group = {
        type = "group";
        name = "toostveen";
        description = "Virtual hosts for Tom Oostveen";
        interval = 20;
        retry_interval = 20;
        tag_names = [
          {
            name = "autokuma";
            value = "toostveen";
          }
        ];
      };
    }
    //
      # let inherit (inputs.nixpkgs.lib) uniqueStrings filter flatten mapAttrsToList attrNames; in uniqueStrings (filter (d: d != "localhost") (flatten (mapAttrsToList (_: c: attrNames c.config.services.nginx.virtualHosts) nixosConfigurations)))
      genAttrs
        [
          "cal.toostveen.nl"
          "fs.toostveen.nl"
          "git.toostveen.nl"
          "im.toostveen.nl"
          "md.toostveen.nl"
          "pass.toostveen.nl"
          "prometheus.toostveen.nl"
          "rss.toostveen.nl"
          "sb.toostveen.nl"
          "toostveen.nl"
          "u.toostveen.nl"
        ]
        (vhost: {
          type = "http";
          name = "toostveen: ${vhost}";
          description = "toostveen vhost ${vhost}";
          expiry_notification = true;
          url = "https://${vhost}";
          accepted_statuscodes = [ "200-399" ];
          notification_name_list = [ "autokuma-toostveen" ];
          tag_names = [
            {
              name = "autokuma";
              value = "toostveen";
            }
            {
              name = "toostveen";
              value = vhost;
            }
          ];
          timeout = 10;
          interval = 60;
          retry_interval = 120;
          parent_name = "toostveen-group";
        });
  };

  sops.secrets.autokuma-toostveen = {
    owner = "autokuma";
    group = "autokuma";
    mode = "0600";

    sopsFile = /${flakeRoot}/secrets/autokuma/autokuma-toostveen.toml.sentinel.secret;
    format = "binary";
    restartUnits = [ "autokuma-local.service" ];
  };

  services.nginx.virtualHosts."uptime.bartoostveen.nl" = {
    enableACME = true;
    forceSSL = true;
    serverAliases = [ "status.bartoostveen.nl" ];
    locations."/" = {
      proxyPass = "http://unix://${config.services.anubis.instances.uptime-kuma.settings.BIND}";
      proxyWebsockets = true;
    };
  };

  services.loki = {
    enable = true;
    configuration = {
      auth_enabled = false;
      server.http_listen_port = 3100;
      common = {
        ring = {
          instance_addr = "127.0.0.1";
          kvstore.store = "inmemory";
        };
        replication_factor = 1;
        path_prefix = config.services.loki.dataDir;
      };
      schema_config.configs = [
        {
          from = "2025-09-01";
          store = "tsdb";
          object_store = "filesystem";
          schema = "v13";
          index = {
            prefix = "index_";
            period = "24h";
          };
        }
      ];
      limits_config.retention_period = "744h";
      compactor = {
        retention_enabled = true;
        compaction_interval = "10m";
        delete_request_store = "filesystem";
      };
      storage_config.filesystem.directory = "${config.services.loki.dataDir}/chunks";
    };
  };

  infra.extraScrapeConfigs.loki.port = config.services.loki.configuration.server.http_listen_port;
}
