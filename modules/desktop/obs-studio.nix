{
  pkgs,
  config,
  lib,
  ...
}:

let
  inherit (lib)
    mkDefault
    ;
in
{
  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = mkDefault true;

    plugins = [
      pkgs.obs-studio-plugins.wlrobs
      pkgs.obs-studio-plugins.obs-tuna
    ];

    package = pkgs.obs-studio.override {
      cudaSupport = config.hardware.nvidia.enabled;
    };
  };
}
