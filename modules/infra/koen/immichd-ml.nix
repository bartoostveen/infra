{
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.nvidia-container-toolkit.enable = true;
  hardware.nvidia.open = false;

  virtualisation.oci-containers.containers.immichd-ml = {
    # renovate: datasource=docker
    image = "ghcr.io/immich-app/immich-machine-learning:v4.0.1-cuda";
    volumes = [ "immichd-ml-model-cache:/cache" ];
    extraOptions = [ "--device=nvidia.com/gpu=0" ];
    ports = [ "10.94.8.128:3003:3003" ];
  };
}
