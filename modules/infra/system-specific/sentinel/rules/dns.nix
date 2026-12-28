{
  groups = [
    {
      name = "dns";
      rules = [
        {
          alert = "DNSQueryFailed";
          annotations = {
            description = "DNS query for {{ $labels.query_name }} ({{ $labels.query_type }}) against {{ $labels.server }} failed.";
            summary = "DNS query failed for {{ $labels.query_name }}";
          };
          expr = "dnsexp_dns_query_success == 0";
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSMissingFromPowerDNS";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} {{ $labels.rr_value }} is present on Cloudflare but missing from PowerDNS.";
            summary = "DNS RR missing from PowerDNS for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-cloudflare"} unless on (query_name, query_type, rr_name, rr_type, rr_value) dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns"}'';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSExtraInPowerDNS";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} {{ $labels.rr_value }} is present in PowerDNS but missing from Cloudflare.";
            summary = "Extra DNS RR in PowerDNS for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns"} unless on (query_name, query_type, rr_name, rr_type, rr_value) dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-cloudflare"}'';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSValueMismatchInPowerDNS";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} has value {{ $labels.rr_value }} on Cloudflare which differs from PowerDNS.";
            summary = "DNS RR value mismatch in PowerDNS for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''((dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-cloudflare"} unless on (query_name, query_type, rr_name, rr_type, rr_value) dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns"}) and on (query_name, query_type, rr_name, rr_type) dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns"})'';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSValueMismatchInCloudflare";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} has value {{ $labels.rr_value }} in PowerDNS which differs from Cloudflare.";
            summary = "DNS RR value mismatch in Cloudflare for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''((dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns"} unless on (query_name, query_type, rr_name, rr_type, rr_value) dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-cloudflare"}) and on (query_name, query_type, rr_name, rr_type) dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-cloudflare"})'';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSZoneNotAuthoritative";
          annotations = {
            description = "Zone {{ $labels.query_name }} is not delegated to our authoritative nameservers (found NS {{ $labels.rr_value }} on Cloudflare).";
            summary = "Zone {{ $labels.query_name }} is not authoritative on our nameservers";
          };
          expr = ''dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-cloudflare",rr_type="NS",rr_value!~"ns[12]\\.bartoostveen\\.nl\\.?"}'';
          for = "5m";
          labels.severity = "warning";
        }
      ];
    }
  ];
}
