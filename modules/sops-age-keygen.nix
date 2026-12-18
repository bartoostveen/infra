{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib)
    escapeShellArg
    getExe'
    stringAfter
    ;

  keyFile = config.sops.age.keyFile;
  escapedKeyFile = escapeShellArg keyFile;
  ageKeygen = getExe' pkgs.age "age-keygen";

  generateKey = ''
    if [ ! -e ${escapedKeyFile} ]; then
      echo "generating post-quantum age key for sops at ${keyFile}..." >&2
      install -d -m 0700 -o root -g root "$(dirname ${escapedKeyFile})"
      ${ageKeygen} -o ${escapedKeyFile}
      chown root:root ${escapedKeyFile}
      chmod 0600 ${escapedKeyFile}
    fi
  '';
in
{
  # This is a bit redundant, but to ensure the setupSecretsForUsers activation script isn't too 'fast'
  system.activationScripts = {
    sopsAgeKeygen = stringAfter [ "specialfs" ] generateKey;
    setupSecretsForUsers = {
      deps = [ "sopsAgeKeygen" ];
      text = "";
    };
  };

  systemd.services.sops-age-keygen = {
    description = "Generate post-quantum age key for sops";

    wantedBy = [ "sysinit.target" ];
    before = [
      "sops-install-secrets-for-users.service"
      "sops-install-secrets.service"
      "sysinit.target"
    ];
    after = [ "local-fs.target" ];
    conflicts = [ "shutdown.target" ];

    unitConfig = {
      DefaultDependencies = false;
      RequiresMountsFor = [ keyFile ];
    };

    path = [
      pkgs.age
      pkgs.coreutils
    ];

    script = ''
      set -eu
      ${generateKey}
    '';

    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      UMask = "0077";
    };
  };
}
