{
  config,
  lib,
  ...
}:

let
  inherit (lib)
    # keep-sorted start
    concatStringsSep
    optionalAttrs
    optionals
    # keep-sorted end
    ;

  alertmanagerJobs = concatStringsSep "|" (
    optionals config.services.prometheus.enable [
      "prometheus"
      "pushgateway"
    ]
    ++ optionals config.services.victoriametrics.enable [
      "victoria-metrics"
      "vmalert.*"
    ]
    ++ [
      "alertmanager"
      "telegraf"
    ]
  );
in
{
  infra.monitoring.groups.srvosAlerts.rules = {
    MonitoringTooManyRestarts = {
      expr = ''changes(process_start_time_seconds{job=~"${alertmanagerJobs}"}[15m]) > 2'';
      for = "2m";
      annotations.description = "Service has restarted more than twice in the last 15 minutes. It might be crashlooping";
    };
    AlertManagerConfigNotSynced = {
      expr = ''count(count_values("config_hash", alertmanager_config_hash)) > 1'';
      for = "2m";
      annotations.description = "Configurations of AlertManager cluster instances are out of sync";
    };
    Filesystem80percentFull = {
      expr = ''disk_used_percent{mode!="ro"} >= 80'';
      for = "10m";
      annotations.description = "{{$labels.instance}} device {{$labels.device}} on {{$labels.path}} got less than 20% space left on its filesystem";
    };
    FilesystemInodesFull = {
      expr = "disk_inodes_free / disk_inodes_total < 0.10";
      for = "10m";
      annotations.description = "{{$labels.instance}} device {{$labels.device}} on {{$labels.path}} got less than 10% inodes left on its filesystem";
    };
    DailyTaskNotRun = {
      expr = ''time() - task_last_run{state="ok",frequency="daily"} > (24 + 6) * 60 * 60'';
      for = "2m";
      annotations.description = "{{$labels.host}}: {{$labels.name}} was not run in the last 24h";
    };
    TenMinutesTaskNotRun = {
      expr = ''time() - task_last_run{state="ok",frequency=""} > (24 + 6) * 60 * 60'';
      for = "2m";
      annotations.description = "{{$labels.host}}: {{$labels.name}} was not run in the last 24h";
    };
    TaskFailed = {
      expr = ''task_last_run{state="fail"}'';
      for = "2m";
      annotations.description = "{{$labels.host}}: {{$labels.name}} failed to run";
    };
    NixpkgsOutOfDate = {
      expr = ''(time() - flake_input_last_modified{input="nixpkgs"}) / (60*60*24) > 7'';
      for = "2m";
      annotations.description = "{{$labels.host}}: nixpkgs flake is older than a week";
    };
    SwapUsing30Percent = {
      expr = "mem_swap_total - (mem_swap_cached + mem_swap_free) > mem_swap_total * 0.3";
      for = "30m";
      annotations.description = "{{$labels.host}} is using 30% of its swap space for at least 30 minutes";
    };
    SystemdServiceFailed = {
      expr = ''systemd_units_active_code{name!~"user@\\d+.service"} == 3'';
      for = "2m";
      annotations.description = "{{$labels.host}} failed to (re)start service {{$labels.name}}";
    };
    RamUsing95Percent = {
      expr = "mem_buffered + mem_free + mem_cached < mem_total * 0.05";
      for = "1h";
      annotations.description = "{{$labels.host}} is using at least 95% of its RAM for at least 1 hour";
    };
    Load15 = {
      expr = "system_load15 / system_n_cpus >= 2.0";
      for = "10m";
      annotations.description = "{{$labels.host}} is running with load15 > 1 for at least 5 minutes: {{$value}}";
    };
    Reboot = {
      expr = "system_uptime < 300";
      for = "2m";
      annotations.description = "{{$labels.host}} just rebooted";
    };
    Uptime = {
      expr = "system_uptime > 2592000";
      for = "2m";
      annotations.description = "{{$labels.host}} has been up for more than 30 days";
    };
    TelegrafDown = {
      expr = ''label_replace(min(up{job=~"telegraf",type!='mobile'}) by (source, job, instance, org), "host", "$1", "instance", "([^.:]+).*") == 0'';
      for = "3m";
      annotations.description = "{{$labels.instance}}: telegraf exporter from {{$labels.instance}} is down";
    };
    Ping = {
      expr = "ping_result_code{type!='mobile'} != 0";
      for = "2m";
      annotations.description = "{{$labels.url}}: ping from {{$labels.instance}} has failed";
    };
    PingHighLatency = {
      expr = "ping_average_response_ms{type!='mobile'} > 5000";
      for = "2m";
      annotations.description = "{{$labels.instance}}: ping probe from {{$labels.source}} is encountering high latency";
    };
    Http = {
      expr = "http_response_result_code != 0";
      for = "2m";
      annotations.description = "{{$labels.server}}: http request from {{$labels.instance}} has failed";
    };
    HttpMatchFailed = {
      expr = "http_response_response_string_match == 0";
      for = "2m";
      annotations.description = "{{$labels.server}}: http body not as expected; status code: {{$labels.status_code}}";
    };
    DnsQuery = {
      expr = "dns_query_result_code != 0";
      for = "2m";
      annotations.description = "{{$labels.domain}} : could retrieve A record {{$labels.instance}} from server {{$labels.server}}: {{$labels.result}}";
    };
    SecureDnsQuery = {
      expr = "secure_dns_state != 0";
      for = "2m";
      annotations.description = "{{$labels.domain}} : could retrieve A record {{$labels.instance}} from server {{$labels.server}}: {{$labels.result}} for protocol {{$labels.protocol}}";
    };
    ConnectionFailed = {
      expr = "net_response_result_code != 0";
      for = "2m";
      annotations.description = "{{$labels.server}}: connection to {{$labels.port}}({{$labels.protocol}}) failed from {{$labels.instance}}";
    };
    Healthchecks = {
      expr = "hc_check_up == 0";
      for = "2m";
      annotations.description = "{{$labels.instance}}: healthcheck {{$labels.job}} fails";
    };
    CertExpiry = {
      expr = "x509_cert_expiry < 7*24*3600";
      for = "2m";
      annotations.description = "{{$labels.instance}}: The TLS certificate from {{$labels.source}} will expire in less than 7 days: {{$value}}s";
    };
    PostfixQueueLength = {
      expr = "avg_over_time(postfix_queue_length[1h]) > 10";
      for = "2m";
      annotations.description = "{{$labels.instance}}: postfix mail queue has undelivered {{$value}} items";
    };
    MdRaidDegradedDisks = {
      expr = "mdstat_degraded_disks > 0";
      for = "2m";
      annotations.description = "{{$labels.instance}}: raid {{$labels.dev}} has failed disks";
    };
    SmartErrors = {
      expr = ''smart_device_health_ok{enabled!="Disabled"} != 1'';
      for = "2m";
      annotations.description = "{{$labels.instance}}: S.M.A.R.T reports: {{$labels.device}} ({{$labels.model}}) has errors";
    };
    OomKills = {
      expr = "increase(kernel_vmstat_oom_kill[5m]) > 0";
      for = "2m";
      annotations.description = "{{$labels.instance}}: OOM kill detected";
    };
    UnusualDiskReadLatency = {
      expr = "rate(diskio_read_time[5m]) / rate(diskio_reads[5m]) > 100 and rate(diskio_reads[5m]) > 0";
      for = "15m";
      annotations.description = "{{$labels.instance}}: Disk latency is growing (read operations > 100ms)";
    };
    UnusualDiskWriteLatency = {
      expr = "rate(diskio_write_time[5m]) / rate(diskio_writes[5m]) > 100 and rate(diskio_writes[5m]) > 0";
      for = "15m";
      annotations.description = "{{$labels.instance}}: Disk latency is growing (write operations > 100ms)";
    };
    Ipv6DadCheck = {
      expr = "ipv6_dad_failures_count > 0";
      for = "2m";
      annotations.description = "{{$labels.host}}: {{$value}} assigned ipv6 addresses have failed duplicate address check";
    };
    HostMemoryUnderMemoryPressure = {
      expr = "rate(kernel_vmstat_pgmajfault[1m]) > 1000";
      for = "2m";
      annotations.description = "{{$labels.instance}}: The node is under heavy memory pressure. High rate of major page faults: {{$value}}";
    };
    Ext4Errors = {
      expr = "ext4_errors_value > 0";
      for = "2m";
      annotations.description = "{{$labels.instance}}: ext4 has reported {{$value}} I/O errors: check /sys/fs/ext4/*/errors_count";
    };
    AlertmanagerSilencesChanged = {
      expr = ''abs(delta(alertmanager_silences{state="active"}[1h])) >= 1'';
      for = "2m";
      annotations.description = "alertmanager: number of active silences has changed: {{$value}}";
    };
  }
  // optionalAttrs config.services.prometheus.enable {
    PrometheusNotConnectedToAlertmanager = {
      expr = "prometheus_notifications_alertmanagers_discovered < 1";
      for = "2m";
      annotations.description = "Prometheus cannot connect the alertmanager\n  VALUE = {{ $value }}\n  LABELS = {{ $labels }}";
    };
    PrometheusRuleEvaluationFailures = {
      expr = "increase(prometheus_rule_evaluation_failures_total[3m]) > 0";
      for = "2m";
      annotations.description = "Prometheus encountered {{ $value }} rule evaluation failures\n  VALUE = {{ $value }}\n  LABELS = {{ $labels }}";
    };
    PrometheusTemplateExpansionFailures = {
      expr = "increase(prometheus_template_text_expansion_failures_total[3m]) > 0";
      for = "0m";
      annotations.description = "Prometheus encountered {{ $value }} template text expansion failures\n  VALUE = {{ $value }}\n  LABELS = {{ $labels }}";
    };
  }
  // optionalAttrs config.services.victoriametrics.enable {
    VmalertRuleErrors = {
      expr = "increase(vmalert_execution_errors_total[5m]) > 0";
      for = "2m";
      annotations.description = "vmalert rule {{$labels.alertname}}{{$labels.recording}} in group {{$labels.group}} fails to evaluate";
    };
    VmalertAlertmanagerErrors = {
      expr = "increase(vmalert_alerts_send_errors_total[5m]) > 0";
      for = "2m";
      annotations.description = "vmalert cannot deliver alerts to {{$labels.addr}}";
    };
  };
}
