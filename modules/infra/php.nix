{ pkgs, ... }:

{
  services.phpfpm = {
    phpOptions."date.timezone" = "Europe/Amsterdam";
    phpPackage = pkgs.php86.buildEnv {
      extensions =
        { enabled, all }:
        enabled
        ++ [
          all.imagick
        ];
    };
  };
}
