{
  config,
  pkgs,
  lib,
  inputs,
  ...
}:

let
  cfg = config.common;

  inherit (builtins)
    # keep-sorted start
    fromJSON
    readFile
    # keep-sorted end
    ;

  inherit (lib)
    # keep-sorted start
    mkDefault
    mkEnableOption
    mkIf
    optionals
    # keep-sorted end
    ;
in
{
  imports = [
    inputs.sops-nix.homeManagerModules.sops
  ];

  options.common.gui = mkEnableOption "GUI packages";

  config = {
    nixpkgs.config.allowUnfree = true;

    home = {
      stateVersion = "27.05";
      enableNixpkgsReleaseCheck = false;

      sessionVariables = {
        EDITOR = "nano";
        SDL_VIDEODRIVER = "wayland";
      };

      shellAliases = {
        cat = "bat";
        pasteclip = "rpaste <(wl-paste) | wl-copy";
      };

      packages = [
        # keep-sorted start
        pkgs.bat
        pkgs.bitwarden-desktop
        pkgs.btop
        pkgs.curl
        pkgs.ffmpeg
        pkgs.forgejo-cli
        pkgs.gh
        pkgs.gopass
        pkgs.htop
        pkgs.incus
        pkgs.invoice
        pkgs.jq
        pkgs.local.downdoc-unstable
        pkgs.nano
        pkgs.nix-init
        pkgs.nix-update
        pkgs.nurl
        pkgs.resolvematrix
        pkgs.ripgrep
        pkgs.wget
        # keep-sorted end
      ]
      ++ optionals cfg.gui [
        # keep-sorted start
        pkgs.kdePackages.kate
        pkgs.kdePackages.krdc
        pkgs.kdePackages.krfb
        pkgs.libreoffice
        pkgs.local.sable-next-desktop
        pkgs.mpv
        pkgs.nerd-fonts.jetbrains-mono
        pkgs.pavucontrol
        pkgs.pdfarranger
        pkgs.pwvucontrol
        pkgs.telegram-desktop
        pkgs.vlc
        pkgs.wl-clipboard
        # keep-sorted end
      ];
    };

    xdg.configFile."google-chrome/NativeMessagingHosts" = mkIf cfg.gui {
      source = "${pkgs.kdePackages.plasma-browser-integration}/etc/chromium/native-messaging-hosts";
      recursive = true;
    };

    systemd.user.services.bitwarden-desktop = {
      Unit = {
        Description = "Bitwarden Desktop";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
      };
      Service = {
        ExecStart = "${pkgs.bitwarden-desktop}/bin/bitwarden --autostart";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    sshAuthSock = {
      enable = true;
      initialization = {
        bash = ''export SSH_AUTH_SOCK="${config.home.homeDirectory}/.bitwarden-ssh-agent.sock"'';
        fish = ''set -x SSH_AUTH_SOCK "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock"'';
        nushell = ''$env.SSH_AUTH_SOCK = "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock"'';
      };
      systemd.socketProviderUnit = "bitwarden-desktop.service";
    };

    services.gpg-agent.pinentry = {
      package = pkgs.writeShellScriptBin "pinentry" ''
        if [ "$XDG_SESSION_TYPE" = "tty" ]; then
          ${lib.getExe pkgs.pinentry-curses} "$@"
        else
          ${lib.getExe pkgs.pinentry-qt} "$@"
        fi
      '';
      program = "pinentry";
    };

    fonts.fontconfig.enable = true;

    programs.home-manager.enable = mkDefault true;

    programs.oh-my-posh = {
      enable = mkDefault true;
      enableBashIntegration = true;
      settings = fromJSON (readFile ./oh-my-posh.json);
    };

    programs.direnv = {
      enable = mkDefault true;
      enableBashIntegration = true;
      nix-direnv.enable = true;
      config.hide_env_diff = true;
    };

    programs.thunderbird = {
      enable = mkDefault cfg.gui;
      settings."mail.openpgp.allow_external_gnupg" = true;
    };

    programs.google-chrome.enable = mkDefault cfg.gui;
    programs.vscode.enable = mkDefault cfg.gui;

    programs.yt-dlp = {
      enable = mkDefault true;
      settings.sponsorblock-mark = "all,-preview";
    };

    programs.bash = {
      enable = mkDefault true;
      enableCompletion = true;
      historyControl = [ "erasedups" ];
      sessionVariables.PROMPT_COMMAND = "history -a; history -n";
    };

    sops.age.keyFile = "${config.home.homeDirectory}/.config/sops/age/keys.txt";
  };
}
