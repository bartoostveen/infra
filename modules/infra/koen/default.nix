{
  config,
  lib,
  ...
}:

let
  inherit (lib)
    mkIf
    ;
in
{
  imports = [
    ./wg.nix
  ];

  services.borgbackup.repos.koen = mkIf (config.networking.hostName == "beacon") {
    authorizedKeys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBJZ6sP7wSxbr56yeFfffUpO4JnfsvjWN4INShrVl6s6"
    ];
    path = "/var/lib/borg/koen";
    user = "borg";
    allowSubRepos = true;
    quota = "100G";
  };
}
