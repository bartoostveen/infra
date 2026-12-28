{
  groups = [
    {
      name = "dns";
      rules = [
        {
          alert = "DNSQueryFailed";
          annotations = {
            description = "DNS query for {{ $labels.query_name }} ({{ $labels.query_type }}) against Cloudflare failed.";
            summary = "DNS query failed for {{ $labels.query_name }}";
          };
          expr = "dnsexp_dns_query_success == 0";
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSDeviatesFromCloudflare";
          annotations = {
            description = "DNS record {{ $labels.query_name }} ({{ $labels.query_type }}) deviates from Cloudflare.";
            summary = "DNS deviation from Cloudflare for {{ $labels.query_name }}";
          };
          expr = ''dnsexp_dns_response_rr_ttl_seconds{server="1.1.1.1"} unless dnsexp_dns_response_rr_ttl_seconds{server!="1.1.1.1"}'';
          for = "5m";
          labels.severity = "warning";
        }
      ];
    }
  ];
}
