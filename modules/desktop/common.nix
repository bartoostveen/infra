{
  pkgs,
  lib,
  inputs,
  smallPkgs,
  ...
}:

let
  inherit (lib)
    makeLibraryPath
    ;
in
{
  imports = [
    inputs.nix-index-database.nixosModules.default
    ../sops-age-keygen.nix
  ];

  boot.loader.grub = {
    enable = true;
    useOSProber = true;
  };

  boot.plymouth = {
    enable = true;
    theme = "nixos-bgrt";
    themePackages = [
      pkgs.nixos-bgrt-plymouth
    ];
  };

  boot.kernelPackages = smallPkgs.linuxKernel.packages.linux_7_4;

  services.resolved.enable = lib.mkDefault true;
  services.kresd.enable = lib.mkForce false;

  environment.systemPackages = [
    # keep-sorted start
    pkgs.age
    pkgs.copyparty
    pkgs.curl
    pkgs.deploy-rs
    pkgs.file
    pkgs.git
    pkgs.man-pages
    pkgs.nix-auth
    pkgs.nix-inspect
    pkgs.nix-output-monitor
    pkgs.nixd
    pkgs.nixfmt
    pkgs.sops
    pkgs.wget
    # keep-sorted end
    (pkgs.writeShellApplication {
      name = "minikube";
      runtimeEnv.LD_LIBRARY_PATH = makeLibraryPath [ pkgs.libvirt ];
      runtimeInputs = [
        pkgs.libvirt
        pkgs.minikube
      ];
      text = ''
        minikube "$@"
      '';
    })
  ];

  programs.nix-index-database.comma.enable = lib.mkDefault true;

  services.dbus.implementation = "dbus";

  programs.nh = {
    enable = lib.mkDefault true;
    clean = {
      enable = true;
      extraArgs = "--keep 2 --keep-since 2d";
      dates = "monthly";
    };
  };

  programs.gnupg.agent = {
    enable = lib.mkDefault true;
    enableSSHSupport = true;
  };

  programs.nano = {
    enable = lib.mkDefault true;
    nanorc = ''
      set historylog
      set multibuffer
      set positionlog
      set locking

      set tabsize 4
      set tabstospaces

      set guidestripe 80
      set constantshow
      set linenumbers
      set mouse
      set indicator

      set afterends
      set zap
      set jumpyscrolling
      set smarthome

      set trimblanks
      set colonparsing

      set atblanks
      set softwrap

      extendsyntax nix formatter ${pkgs.nixfmt}
    '';
  };

  services.openssh = {
    enable = lib.mkDefault true;
    settings = {
      UseDns = true;
      PasswordAuthentication = false;
      X11Forwarding = true;
    };
  };

  nix = {
    daemonIOSchedClass = lib.mkDefault "idle";
    daemonCPUSchedPolicy = lib.mkDefault "idle";

    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
        "pipe-operators"
      ];
    };

    channel.enable = lib.mkForce false;
  };

  documentation = {
    nixos.enable = false;
    dev.enable = true;
  };

  sops.age.keyFile = "/var/lib/sops-nix/key.txt";

  systemd.services.nix-daemon.serviceConfig.Slice = "-.slice";
  environment.variables = {
    NIX_REMOTE = "daemon";
    NH_SHOW_ACTIVATION_LOGS = 1;
  };

  services.libinput.enable = lib.mkForce true;
  services.flatpak.enable = lib.mkDefault true;
}
