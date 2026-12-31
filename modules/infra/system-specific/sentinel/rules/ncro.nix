{
  groups = [
    {
      name = "Ncro";
      rules = [
        {
          alert = "NcroNarinfoErrorRateHigh";
          annotations = {
            description = ''
              {{ $labels.job }} on {{ $labels.instance }} has a narinfo error ratio of {{ printf "%.2f" $value }} over the last 15 minutes.
              VALUE = {{ $value }}
              LABELS = {{ $labels }}
            '';
            summary = "ncro narinfo error rate high ({{ $labels.instance }})";
          };
          expr = ''
            (
              sum by (job, instance) (rate(ncro_narinfo_requests_total{status="error"}[15m]))
              /
              sum by (job, instance) (rate(ncro_narinfo_requests_total[15m]))
            ) > 0.9
            and
            sum by (job, instance) (rate(ncro_narinfo_requests_total[15m])) > 0.05
          '';
          for = "15m";
          labels.severity = "warning";
        }
        {
          alert = "NcroNarHedgeFailureRateHigh";
          annotations = {
            description = ''
              {{ $labels.job }} on {{ $labels.instance }} is recording {{ printf "%.2f" $value }} NAR upstream failures per NAR request over the last 15 minutes.
              VALUE = {{ $value }}
              LABELS = {{ $labels }}
            '';
            summary = "ncro NAR upstream failures high ({{ $labels.instance }})";
          };
          expr = ''
            (
              sum by (job, instance) (rate(ncro_nar_hedge_failures_total[15m]))
              /
              sum by (job, instance) (rate(ncro_nar_requests_total[15m]))
            ) > 0.5
            and
            sum by (job, instance) (rate(ncro_nar_requests_total[15m])) > 0.05
          '';
          for = "15m";
          labels.severity = "warning";
        }
      ];
    }
  ];
}
