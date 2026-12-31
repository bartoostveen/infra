{
  config,
  lib,
  modulesPath,
  ...
}:

let
  inherit (lib)
    mkDefault
    ;
in
{
  imports = [
    "${modulesPath}/installer/scan/not-detected.nix"
  ];

  assertions = [
    {
      assertion = config.systemd.network.networks."10-uplink".networkConfig ? Address;
      message = ''
        The machine IPv6 address must be set to
        `systemd.network.networks."10-uplink".networkConfig.Address`
      '';
    }
  ];

  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "ahci"
    "sd_mod"
    "nvme"
  ];

  boot.kernelModules = [ "kvm-amd" ];
  hardware.cpu.amd.updateMicrocode = mkDefault config.hardware.enableRedistributableFirmware;

  networking.useNetworkd = true;
  networking.useDHCP = false;
  networking.timeServers = [
    "ntp1.hetzner.de"
    "ntp2.hetzner.com"
    "ntp3.hetzner.de"
  ];

  systemd.network.networks."10-uplink" = {
    matchConfig.Name = mkDefault "en* eth0";
    networkConfig.DHCP = "ipv4";
    networkConfig.Gateway = "fe80::1";
    networkConfig.IPv6AcceptRA = "no";
  };

  systemd.network.networks."01-disable-usb0" = {
    matchConfig.Driver = "cdc_ether";
    linkConfig.RequiredForOnline = false;
    networkConfig.IPv6AcceptRA = false;
    networkConfig.DHCP = false;
  };

  boot.initrd.systemd.network.networks."10-uplink" = config.systemd.network.networks."10-uplink";

  infra.boot.consoles = mkDefault [ ];
}
