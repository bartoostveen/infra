{
  inputs,
  pkgs,
  config,
  lib,
  ...
}:

let
  inherit (lib)
    # keep-sorted start
    genAttrs'
    nameValuePair
    range
    # keep-sorted end
    ;
in
{
  imports = [
    inputs.plasma-manager.homeModules.plasma-manager
  ];

  home.packages = [
    pkgs.kdePackages.breeze-gtk
    pkgs.kdePackages.kde-gtk-config
  ];

  programs.plasma = {
    enable = true;
    workspace = {
      lookAndFeel = "org.kde.breezedark.desktop";
      cursor = {
        theme = "Breeze-Dark";
        size = 24;
      };
      iconTheme = "breeze-dark";
    };
    shortcuts = {
      "services/Alacritty.desktop"."New" = "Meta+Return";
      kwin = genAttrs' (range 1 4 |> map toString) (
        i: nameValuePair "Window to Desktop ${i}" "Ctrl+Shift+F${i}"
      );
    };
    configFile = {
      baloofilerc."Basic Settings".Indexing-Enabled = false;
      kdeglobals.General = {
        AccentColor = "0,85,255";
        TerminalApplication = "alacritty";
        TerminalService = "Alacritty.desktop";
      };
      kiorc.Confirmations = {
        ConfirmDelete = false;
        ConfirmEmptyTrash = true;
      };
      ksmserverrc.General.loginMode = "emptySession";
      kwinrc = {
        Desktops = {
          Id_1 = "32f7aab7-d3d2-463f-897b-3795a776364c";
          Number = 4;
          Rows = 1;
        };
        EdgeBarrier.EdgeBarrier = 10;
        Effect-slide = {
          HorizontalGap = 0;
          VerticalGap = 0;
        };
        Effect-zoom = {
          MousePointer = 1;
          UsePatternUpscaler = false;
        };
        Plugins = {
          blurEnabled = true;
          mousemarkEnabled = true;
          sheetEnabled = true;
          wobblywindowsEnabled = true;
        };
        TabBox.DesktopMode = 0;
        Tiling.padding = 4;
        Windows = {
          FocusStealingPreventionLevel = 0;
          RollOverDesktops = true;
        };
        Xwayland.Scale = 1.5;
        "org.kde.kdecoration2".ButtonsOnLeft = "MSF";
      };
      kxkbrc.Layout = {
        DisplayNames = ",";
        LayoutList = "us,us";
        Use = true;
        VariantList = "euro,intl";
      };
      plasma-localerc.Formats.LANG = "en_US.UTF-8";
      plasmanotifyrc.Jobs.PermanentPopups = false;
      spectaclerc = {
        GuiConfig.captureMode = 0;
        ImageSave.imageSaveLocation = "file://${config.home.homeDirectory}/Pictures/Screenshots";
      };
    };
  };
}
