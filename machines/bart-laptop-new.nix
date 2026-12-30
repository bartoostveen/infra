{
  pkgs,
  config,
  flakeRoot,
  ...
}:

{
  imports = [
    ./bart-laptop-new.hardware.nix

    ../modules/infra/backup
    ../modules/infra/cache.nix

    ../modules/wireguard.nix

    ../modules/desktop/users/bart.nix

    # keep-sorted start
    ../modules/desktop/android.nix
    ../modules/desktop/audio.nix
    ../modules/desktop/bluetooth.nix
    ../modules/desktop/common.nix
    ../modules/desktop/fonts.nix
    ../modules/desktop/i18n.nix
    ../modules/desktop/kde.nix
    ../modules/desktop/kvm.nix
    ../modules/desktop/network-profiles.nix
    ../modules/desktop/networking.nix
    ../modules/desktop/podman.nix
    ../modules/desktop/printing.nix
    ../modules/desktop/sudo.nix
    # keep-sorted end
  ];

  boot.binfmt.emulatedSystems = [ "aarch64-linux" ];

  boot.loader = {
    efi.canTouchEfiVariables = true;

    grub = {
      enable = true;
      devices = [ "nodev" ];
      efiSupport = true;
      useOSProber = true;
    };
  };

  boot.kernel.sysctl."vm.swappiness" = 20;

  hardware.graphics = {
    enable = true;

    extraPackages = [
      pkgs.intel-compute-runtime
      pkgs.intel-media-driver
      pkgs.libvdpau-va-gl
      pkgs.vpl-gpu-rt
    ];
  };

  environment.sessionVariables = {
    LIBVA_DRIVER_NAME = "iHD";
  };

  networking.wireguard = {
    useNetworkd = true;
    interfaces.wg-snt = {
      ips = [
        "172.30.149.116/32"
        "fd0d:c7a1:e166:ca6c::116/128"
      ];
      listenPort = 51822;
      privateKeyFile = config.sops.secrets.wg-secret.path;
      peers = [
        {
          publicKey = "IlMJO6p4HoKhVMVcP+8BJNmPnYp6jnjHP0PxEmBCIis=";
          allowedIPs = [
            "172.30.149.0/24"
            # "130.89.0.0/16"
            "10.89.0.0/16"
            "2001:67c:2564::/48"
            "fd0d:c7a1:e166::/64"
          ];
          endpoint = "vpn2.snt.utwente.nl:51820";
          persistentKeepalive = 25;
        }
      ];
    };
  };

  systemd.network.networks."40-wg-snt" = {
    dns = [ "10.89.149.19" ];
    domains = [ "snt" ];
  };

  sops.secrets.wg-secret = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/non-infra/wg-snt.secret;
    reloadUnits = [ "systemd-networkd.service" ];
  };

  infra.wireguard = {
    enable = true;
    wgap = true;
  };
  infra.backup.enableDefaults = true;

  programs.steam.enable = true;

  system.stateVersion = "27.05";
}
