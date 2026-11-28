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
      # TODO: upgrade to 27.05
      stateVersion = "26.11";
      enableNixpkgsReleaseCheck = false;

      sessionVariables = {
        EDITOR = "nano";
        SDL_VIDEODRIVER = "wayland";
      };

      shellAliases = {
        cat = "bat";
      };

      packages = [
        # keep-sorted start
        pkgs.bat
        pkgs.btop
        pkgs.curl
        pkgs.dust
        pkgs.ffmpeg
        pkgs.forgejo-cli
        pkgs.gh
        pkgs.glab
        pkgs.gopass
        pkgs.htop
        pkgs.incus
        pkgs.invoice
        pkgs.jq
        pkgs.meteor-git
        pkgs.nano
        pkgs.nix-init
        pkgs.nurl
        pkgs.resolvematrix
        pkgs.ripgrep
        pkgs.tomlq
        pkgs.unzip
        pkgs.wget
        pkgs.zip
        # keep-sorted end
      ]
      ++ optionals cfg.gui [
        # keep-sorted start
        pkgs.discord
        pkgs.kdePackages.kate
        pkgs.kdePackages.krdc
        pkgs.kdePackages.krfb
        pkgs.libreoffice
        pkgs.local.sable-next-desktop
        pkgs.localsend
        pkgs.mpv
        pkgs.nerd-fonts.jetbrains-mono
        pkgs.nextcloud-client
        pkgs.pavucontrol
        pkgs.pdfarranger
        pkgs.pwvucontrol
        pkgs.signal-desktop
        pkgs.teams-for-linux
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

    programs.home-manager.enable = true;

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

    services.nextcloud-client = {
      enable = mkDefault cfg.gui;
      startInBackground = mkDefault true;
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
