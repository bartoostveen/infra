{
  lib,
  ...
}:

let
  inherit (lib)
    types
    mkOption
    ;

  inherit (types)
    attrs
    attrsOf
    ;
in
{
  options.infra.extraScrapeConfigs = mkOption {
    description = "List of targets that can be monitored by Prometheus on this host";
    type = attrsOf attrs;
    default = { };
  };
}
