{ pkgs, ... }:

{
  fonts = {
    enableDefaultPackages = true;
    enableGhostscriptFonts = true;
    fontconfig.useEmbeddedBitmaps = true;
    fontDir.enable = true;

    packages = [
      pkgs.nerd-fonts.jetbrains-mono
      pkgs.scientifica
      pkgs.atkinson-hyperlegible
      (pkgs.scientifica.overrideAttrs (_o: {
        nativeBuildInputs = [ pkgs.nerd-font-patcher ];
        postInstall = ''
          mkdir -p $out/share/fonts/truetype/{scientifica,scientifica-nerd}
          for f in $out/share/fonts/truetype/scientifica/*.ttf; do
            nerd-font-patcher --complete --outputdir $out/share/fonts/truetype/scientifica-nerd/ $f
          done
        '';
      }))
    ];
  };
}
