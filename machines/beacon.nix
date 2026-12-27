{ inputs, ... }:

{
  imports = [
    inputs.disko.nixosModules.disko
    ./beacon.disk-config.nix

    # inputs.nixos-facter-modules.nixosModules.facter

    inputs.srvos.nixosModules.server

    ../modules/wireguard.nix

    # keep-sorted start
    ../modules/infra/alertmanager.nix
    ../modules/infra/alloy.nix
    ../modules/infra/backup
    ../modules/infra/common.nix
    ../modules/infra/dns-cluster.nix
    ../modules/infra/dns.nix
    ../modules/infra/fail2ban.nix
    ../modules/infra/forgejo-actions.nix
    ../modules/infra/git.nix
    ../modules/infra/networking.nix
    ../modules/infra/nix.nix
    ../modules/infra/podman.nix
    # keep-sorted end

    ../modules/infra/koen
    ../modules/infra/koen/immichd-ml.nix
  ];

  # facter.reportPath = ./beacon.json;

  infra.wireguard.enable = true;

  infra.dnsCluster = {
    enable = true;
    role = "autosecondary";
  };

  infra.forgejo-actions = {
    enable = true;
    amount = 2;
  };

  infra.backup = {
    enableDefaults = true;
    postgres.enable = true;
  };

  system.stateVersion = "27.05";
}
