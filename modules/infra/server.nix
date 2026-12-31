{
  lib,
  options,
  pkgs,
  ...
}:

let
  inherit (lib)
    # keep-sorted start
    mkDefault
    optionalAttrs
    # keep-sorted end
    ;
in
{
  programs.git.package = mkDefault pkgs.gitMinimal;

  environment = {
    variables.BROWSER = "echo";
    stub-ld.enable = mkDefault false;
  };

  boot.loader.grub.configurationLimit = mkDefault 5;
  boot.loader.systemd-boot.configurationLimit = mkDefault 5;

  fonts.fontconfig.enable = mkDefault false;
  programs.command-not-found.enable = mkDefault false;

  xdg = {
    autostart.enable = mkDefault false;
    icons.enable = mkDefault false;
    menus.enable = mkDefault false;
    mime.enable = mkDefault false;
    sounds.enable = mkDefault false;
  };

  programs.vim = {
    defaultEditor = mkDefault true;
  }
  // optionalAttrs (options.programs.vim ? enable) {
    enable = mkDefault true;
  };

  networking.firewall.enable = true;

  # Delegate the hostname setting to cloud-init by default
  # lower prio than lib.mkDefault
  networking.hostName = lib.mkOverride 1337 "";

  security.sudo.wheelNeedsPassword = false;

  services.openssh.enable = true;
  services.resolved.settings.Resolve.LLMNR = mkDefault "false";

  time.timeZone = mkDefault "UTC";

  users.mutableUsers = false;

  systemd = {
    enableEmergencyMode = false;
    sleep.settings.Sleep = {
      AllowSuspend = "no";
      AllowHibernation = "no";
    };
    settings.Manager = {
      RuntimeWatchdogSec = mkDefault "15s";
      RebootWatchdogSec = mkDefault "30s";
      KExecWatchdogSec = mkDefault "1m";
    };
  };

  virtualisation.vmVariant.virtualisation.graphics = mkDefault false;
}
