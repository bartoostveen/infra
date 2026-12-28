{
  config,
  inputs,
  lib,
  connectivity,
  ...
}:

let
  inherit (inputs.dns.lib.combinators)
    letsEncrypt
    ;

  addrsFor =
    host:
    let
      ips = connectivity.ipsFor host;
    in
    {
      A = builtins.filter (ip: !(lib.hasInfix ":" ip)) ips;
      AAAA = builtins.filter (lib.hasInfix ":") ips;
    };

  sentinel = addrsFor "sentinel";
  vector = addrsFor "vector";
  prism = addrsFor "prism";

  # Keep Cloudflare NS/SOA metadata for now; update when cutting over authoritative NS.
  cfSoa = nameServer: serial: {
    inherit nameServer serial;
    adminEmail = "dns.cloudflare.com.";
    refresh = 10000;
    retry = 2400;
    expire = 604800;
    minimum = 3600;
  };

  cfNs = ns: "${ns}.ns.cloudflare.com.";
  keira = cfNs "keira";
  vern = cfNs "vern";
  dimitris = cfNs "dimitris";
  peaches = cfNs "peaches";

  mxTo = exchange: [
    {
      preference = 10;
      inherit exchange;
    }
  ];

  # DANE-EE (3): match end-entity certificate directly (no CA validation)
  # SPKI (1): hash the SubjectPublicKeyInfo rather than the full certificate
  # SHA-256 (1): use SHA-256 digest of the selected data
  daneTlsa = certificate: [
    {
      certUsage = "dane-ee";
      selector = "spki";
      matchingType = "sha256";
      inherit certificate;
    }
  ];

  dmarcTxt = rua: [ "v=DMARC1; p=quarantine; adkim=s; aspf=s; rua=mailto:${rua}" ];
  tlsrptTxt = rua: [ "v=TLSRPTv1; rua=mailto:${rua}" ];
  spf = "v=spf1 mx -all";

  mailSrv = target: [
    {
      service = "imaps";
      proto = "tcp";
      priority = 5;
      weight = 0;
      port = 993;
      inherit target;
    }
    {
      service = "submissions";
      proto = "tcp";
      priority = 5;
      weight = 0;
      port = 465;
      inherit target;
    }
    {
      service = "submission";
      proto = "tcp";
      priority = 5;
      weight = 0;
      port = 587;
      inherit target;
    }
  ];

  ldapSrv = target: [
    {
      service = "ldaps";
      proto = "tcp";
      priority = 0;
      weight = 5;
      port = 6636;
      inherit target;
    }
    {
      service = "ldap";
      proto = "tcp";
      priority = 0;
      weight = 5;
      port = 3389;
      inherit target;
    }
  ];
in
{
  infra.powerdns.zones = lib.mkIf (config.infra.dnsCluster.role == "primary") {
    "bartoostveen.nl" = sentinel // {
      SOA = cfSoa keira 2055014115;
      NS = [
        keira
        vern
      ];
      CAA = letsEncrypt "postmaster@bartoostveen.nl";
      MX = mxTo "mx.bartoostveen.nl.";
      SRV = (mailSrv "bartoostveen.nl.") ++ (ldapSrv "auth.bartoostveen.nl.");
      TXT = [
        spf
        "ircnet-cloak-verification=d1748c96-81a1-4ecb-a4f4-0c6d6c825e6c"
        "google-site-verification=NHcZyZtDpw26GtEm4xnGbwdtYRxpZC5uMdmlAzOtB9s"
      ];
      subdomains = {
        "*".CNAME = [ "bartoostveen.nl." ];
        "bart-server" = sentinel;
        "mx" = sentinel;
        "prism" = prism;
        "vector" = vector;
        "continuwuity-old".CNAME = [ "vector.bartoostveen.nl." ];
        "hydra".CNAME = [ "vector.bartoostveen.nl." ];
        "images".CNAME = [ "vector.bartoostveen.nl." ];
        "queue.hydra".CNAME = [ "vector.bartoostveen.nl." ];
        "sentinel".CNAME = [ "bart-server.bartoostveen.nl." ];
        "server.continuwuity-old".CNAME = [ "vector.bartoostveen.nl." ];
        "vault".CNAME = [ "vector.bartoostveen.nl." ];
        "_25._tcp.mx".TLSA = daneTlsa "5f8f1be21f1532c309ddc3f55f76d5c4923dfcdf41f8ab23522e47f081182730";
        "_dmarc".TXT = dmarcTxt "postmaster@bartoostveen.nl";
        "_git-pages-forge-allowlist.build-helm-chart".TXT = [
          "https://git.bartoostveen.nl/bart/build-helm-chart.nix.git"
        ];
        "_git-pages-forge-allowlist.nix-vert".TXT = [ "https://git.bartoostveen.nl/bart/vert-nix.git" ];
        "_git-pages-forge-allowlist.test.nix-vert".TXT = [
          "https://git.bartoostveen.nl/bart/vert-nix.git"
        ];
        "mail._domainkey".TXT = [
          "v=DKIM1;p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAwwc/4uVHJc60nUrBn6DgRq5oE6ZslMQowirG36R0nr6jPoLvsxbmapHBBWJuGIfQCk564Ug70l+OZ7B/NdVGUaUQZkRFKlgs+yGme7O9H/4N6NDw6hR9OlmirQmz8vFUVrOD5QCTHONH3OcaXjvAFYaZPSX62k4UTwDJRnjgVPTFCEPcg94+0mL3MPwxNVHC8t67wTCcO/wQ+oFVWQ2CxTpTUWejJjjj2wAAhzm30OBL+nLxYtYW8LcF6UY8BQjwLUCiw3fqJQeZKkhJiqDinHKhLMD6L8sOteQX+qe2MH2GOOVbW4VQqQgKHqAce+zQBmn3W+UCe+E33KR9T0BrlQIDAQAB"
        ];
        "_smtp._tls".TXT = tlsrptTxt "postmaster@bartoostveen.nl";
      };
    };

    "boostveen.nl" = sentinel // {
      SOA = cfSoa keira 2055014116;
      NS = [
        keira
        vern
      ];
      MX = mxTo "mx.bartoostveen.nl.";
      SRV = (mailSrv "boostveen.nl.") ++ (ldapSrv "auth.boostveen.nl.");
      TXT = [ spf ];
      subdomains = {
        "prism.node" = prism;
        "sentinel.node" = sentinel;
        "vector.node" = vector;
        "autoconfig".CNAME = [ "sentinel.node.boostveen.nl." ];
        "isola".CNAME = [ "vector.node.boostveen.nl." ];
        "paste".CNAME = [ "vector.node.boostveen.nl." ];
        "search".CNAME = [ "pages.bartoostveen.nl." ];
        "test.search".CNAME = [ "pages.bartoostveen.nl." ];
        "_dmarc".TXT = dmarcTxt "postmaster@bartoostveen.nl";
        "_git-pages-forge-allowlist.search".TXT = [
          "https://git.bartoostveen.nl/bart/search.boostveen.nl.git"
        ];
        "_git-pages-forge-allowlist.test.search".TXT = [
          "https://git.bartoostveen.nl/bart/search.boostveen.nl.git"
        ];
        "mail._domainkey".TXT = [
          "v=DKIM1; p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAqZ4ShN29iXBziEVHV+nJaaj4asv+Ir7f84ov/05xh67HDrLiFnMEk4qVpZWo8deAGGBOAXo9tQrattxRAEGQKs80kuQZxdD4n62TRGIyrOIMejnZ0CmpHgFJ+3tasb9xqZQgk9kcr9Nuoe8lKtbyUr+EGejvWjISuuDE4EJfP0GMvGJOgpiiltFSkUAyrLM8K5ve4KLhiVKHYeAb9hJOB1K0chDB7vAxmeA/kTB8T4RPVnQspRxtmWJY0ZFItw+susTkKN3EBjWNDCO9Kp1m9DX0NW1e/CFDTVnA+sL3WKdnKZNQd5wdpNSvK/rymWXDnM0dCp6ZdPIvL6xhmrOnQIDAQAB"
        ];
      };
    };

    "vitune.app" = sentinel // {
      SOA = cfSoa dimitris 2055014118;
      NS = [
        dimitris
        peaches
      ];
      MX = mxTo "mx.bartoostveen.nl.";
      SRV = mailSrv "vitune.app.";
      TXT = [
        spf
        "google-site-verification=S0HLV4Me2HIzOMDJdmx1maK1wzinX_GIFsQEBVSzulo"
      ];
      subdomains = {
        "*".CNAME = [ "vitune.app." ];
        "repo".CNAME = [ "bartoostveen.github.io." ];
        "vert".CNAME = [ "vector.bartoostveen.nl." ];
        "_dmarc".TXT = dmarcTxt "postmaster@vitune.app";
        "mail._domainkey".TXT = [
          "v=DKIM1;p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDJA09RgbQLdic3QrT8YFfXt2lgjn9ERPf/t//bhoTLZqGGkXSKFSZPqGs9393QbND1mCloe+USWklc3j8jr42sij5GfYJv7H6EqVL9b77A6ZMbECLTnqYya+PQikUnrT5IRW1xa2JdTe9dlUimlLPNodGtvWGm2UzfRbWtQ48EUQIDAQAB"
        ];
      };
    };

    "omeduostuurcentenneef.nl" = sentinel // {
      SOA = cfSoa dimitris 2055014116;
      NS = [
        dimitris
        peaches
      ];
      MX = mxTo "mx.bartoostveen.nl.";
      SRV = mailSrv "omeduostuurcentenneef.nl.";
      TXT = [ spf ];
      subdomains = {
        "*".A = sentinel.A;
        "_discord".TXT = [ "dh=ff35ac29fc131154c4cc3ccfbeb4a26945b68f70" ];
        "_dmarc".TXT = dmarcTxt "postmaster@omeduostuurcentenneef.nl";
        "mail._domainkey".TXT = [
          "v=DKIM1;p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQCuLIDQD+8h8oJOwdw0LRY4VGhozq/osLrIDOLbbpzit2jDxOyNWcBw4woAy3n+DQ/Hsunj71E0K2a9KeX6KoyoHP8hE6AOiOGvIQeI9LI4YT2OvZPQ1+gg2TVMiPTJ9gcepnrWv0jZY0KN+vxv6lHgzkukt5AV3ZEgGEPA7ee8VwIDAQAB"
        ];
      };
    };

    "popkoorklankkleur.nl" = vector // {
      SOA = cfSoa dimitris 2055014117;
      NS = [
        dimitris
        peaches
      ];
      CAA = letsEncrypt "postmaster@popkoorklankkleur.nl";
      MX = mxTo "mx.popkoorklankkleur.nl.";
      SRV = (mailSrv "popkoorklankkleur.nl.") ++ (ldapSrv "auth.popkoorklankkleur.nl.");
      TXT = [
        spf
        "google-site-verification=vCtXT3iDuwfqwcZJp96QLJbmM5p8UIy05E168uiDG2s"
      ];
      subdomains = {
        "*".CNAME = [ "popkoorklankkleur.nl." ];
        "mx" = vector;
        "www".CNAME = [ "popkoorklankkleur.nl." ];
        "_25._tcp.mx".TLSA = daneTlsa "d5e844990f57e7b71ccc6f5eec3de51e962d296d72c328d370f9120e67e09e57";
        "_dmarc".TXT = dmarcTxt "postmaster@popkoorklankkleur.nl";
        "mail._domainkey".TXT = [
          "v=DKIM1;p=MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA1oQ8iI/5KOHwJimdCej9ZEIG+Q4OkOAzuORQR68w4aKLm5tpFtCOFO3zvXpIRE4CEQ6GZn9Ens6oVQRzsKFWPdnM5+vLJjaXacvsVtKewc//lyLsI4Yd2V7ohYk1tzs0fabWu9Xtsi8VyOOgbzDs7DNehP5Y8UnoVet1A0cBwHZ6nCVXU+cyUYAe/bsvJqAkPOoFC1v8aOEjhekT7ydyoUUp3/DFC5UGxadDAW3XGCcflAk6f5Rtzg72ehrg9qqNf1JhStE75WQ3S/fqOkqGJSmqHb3ngI7K3GvUsY2WNnWRr24kovZ5WyWHp2eyaRzyC+UFqbIhey5pWvz+OW6PwQIDAQAB"
        ];
        "_smtp._tls".TXT = tlsrptTxt "postmaster@popkoorklankkleur.nl";
      };
    };
  };
}
