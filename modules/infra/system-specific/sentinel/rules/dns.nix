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
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} {{ $labels.rr_value }} is present in public DNS (Unbound) but missing from PowerDNS.";
            summary = "DNS RR missing from PowerDNS for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''
            max by (query_name, query_type, rr_name, rr_type, rr_value) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
            )
            unless on (query_name, query_type, rr_name, rr_type, rr_value)
            max by (query_name, query_type, rr_name, rr_type, rr_value) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
            )
          '';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSExtraInPowerDNS";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} {{ $labels.rr_value }} is present in PowerDNS but missing from public DNS (Unbound).";
            summary = "Extra DNS RR in PowerDNS for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''
            max by (query_name, query_type, rr_name, rr_type, rr_value) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
            )
            unless on (query_name, query_type, rr_name, rr_type, rr_value)
            max by (query_name, query_type, rr_name, rr_type, rr_value) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
            )
          '';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSValueMismatchInPowerDNS";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} has value {{ $labels.rr_value }} in public DNS (Unbound) which differs from PowerDNS.";
            summary = "DNS RR value mismatch in PowerDNS for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''
            (
              max by (query_name, query_type, rr_name, rr_type, rr_value) (
                dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
              )
              unless on (query_name, query_type, rr_name, rr_type, rr_value)
              max by (query_name, query_type, rr_name, rr_type, rr_value) (
                dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
              )
            )
            and on (query_name, query_type, rr_name, rr_type)
            max by (query_name, query_type, rr_name, rr_type) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
            )
          '';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSValueMismatchInUnbound";
          annotations = {
            description = "RR {{ $labels.rr_name }} {{ $labels.rr_type }} has value {{ $labels.rr_value }} in PowerDNS which differs from public DNS (Unbound).";
            summary = "DNS RR value mismatch in Unbound for {{ $labels.rr_name }} ({{ $labels.rr_type }})";
          };
          expr = ''
            (
              max by (query_name, query_type, rr_name, rr_type, rr_value) (
                dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-powerdns",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
              )
              unless on (query_name, query_type, rr_name, rr_type, rr_value)
              max by (query_name, query_type, rr_name, rr_type, rr_value) (
                dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
              )
            )
            and on (query_name, query_type, rr_name, rr_type)
            max by (query_name, query_type, rr_name, rr_type) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",rr_section="answer",rr_type!~"RRSIG|NSEC|NSEC3|DS"}
            )
          '';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSZoneNotAuthoritative";
          annotations = {
            description = "Zone {{ $labels.query_name }} is not delegated to our authoritative nameservers (found NS {{ $labels.rr_value }} in public DNS (Unbound)).";
            summary = "Zone {{ $labels.query_name }} is not authoritative on our nameservers";
          };
          expr = ''max by (query_name, rr_name, rr_type, rr_value) (dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",rr_section="answer",rr_type="NS",rr_value!~"ns[12]\\.bartoostveen\\.nl\\.?"})'';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSSOASerialMismatch";
          annotations = {
            description = "Zone {{ $labels.query_name }} has different SOA records (serial mismatch) across dns-exporter jobs.";
            summary = ''SOA serial mismatch for {{ $labels.query_name }}: {{ range $i, $r := printf `max by (server, rr_value) (dnsexp_dns_response_rr_ttl_seconds{job=~"sentinel-dns-exporter-(unbound|powerdns)",query_name="%s",query_type="SOA",rr_section="answer",rr_type="SOA"})` $labels.query_name | query }}{{ if $i }}, {{ end }}{{ $r.Labels.server }}={{ $r.Labels.rr_value }}{{ end }}'';
          };
          expr = ''count by (query_name) (count by (query_name, rr_value) (dnsexp_dns_response_rr_ttl_seconds{job=~"sentinel-dns-exporter-(unbound|powerdns)",query_type="SOA",rr_section="answer",rr_type="SOA"})) > 1'';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSSECKeyMissing";
          annotations = {
            description = "Zone {{ $labels.query_name }} has no DNSKEY record returned by {{ $labels.server }} ({{ $labels.job }}).";
            summary = "DNSKEY missing for {{ $labels.query_name }}";
          };
          expr = ''
            max by (job, server, query_name, query_type) (
              dnsexp_dns_query_success{query_type="DNSKEY"} == 1
            )
            unless on (job, server, query_name)
            max by (job, server, query_name) (
              dnsexp_dns_response_rr_ttl_seconds{query_type="DNSKEY",rr_section="answer",rr_type="DNSKEY"}
            )
          '';
          for = "5m";
          labels.severity = "warning";
        }
        {
          alert = "DNSSECDSMissing";
          annotations = {
            description = "Zone {{ $labels.query_name }} has no DS record returned by {{ $labels.server }} ({{ $labels.job }}).";
            summary = "DS record missing for {{ $labels.query_name }}";
          };
          expr = ''
            max by (job, server, query_name, query_type) (
              dnsexp_dns_query_success{job="sentinel-dns-exporter-unbound",query_type="DS"} == 1
            )
            unless on (job, server, query_name)
            max by (job, server, query_name) (
              dnsexp_dns_response_rr_ttl_seconds{job="sentinel-dns-exporter-unbound",query_type="DS",rr_section="answer",rr_type="DS"}
            )
          '';
          for = "5m";
          labels.severity = "warning";
        }
      ];
    }
  ];
}
