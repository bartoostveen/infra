{
  config,
  pkgs,
  flakeRoot,
  ...
}:

{
  nix.settings.trusted-users = [ "bart" ];

  users.users.bart = {
    isNormalUser = true;
    description = "Bart Oostveen";

    extraGroups = [
      "networkmanager"
      "wheel"
      "kvm"
      "adbusers"
      "docker"
      "audio"
      "bluetooth"
      "seat"
      "lp"
      "scanner"
      "libvirtd"
      "qemu-libvirtd"
      "wireshark"
      "dialout"
    ];

    hashedPasswordFile = config.sops.secrets.bart-password.path;

    openssh.authorizedKeys.keys = [
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMdc+Tbt0d+pHMYrDjrT3Ui09NV38T3bFWk/OMEL4Dp6 u0_a374@bart-phone"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIE4zwjOqILG37umIJNYYSMjveYzmwjOw/pTdfLbcsaSP bart@bart-laptop-new"
      "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAJ38XOn6VETxKPzT5SS1s3GexJmUV4P9aTNSe71DpFW bart@bart-pc"
    ];

    packages =
      let
        rpaste = pkgs.writeShellApplication {
          name = "rpaste";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.curl
          ];
          text = ''
            if [ "$#" -ne 1 ]; then
              echo "usage: rpaste FILE" >&2
              exit 2
            fi

            token_file="''${RPASTE_TOKEN_FILE:-${config.sops.secrets.rustypaste-auth-tokens.path}}"
            if ! [ -r "$token_file" ]; then
              echo "rpaste: cannot read token file: $token_file" >&2
              exit 1
            fi

            token=$(head -n 1 "$token_file")

            exec curl --fail --show-error --silent \
              -F "file=@$1" \
              -H "Authorization: Bearer $token" \
              https://paste.boostveen.nl
          '';
        };
      in
      [ rpaste ];
  };

  infra.backup.jobs.state.paths = [ "/home/bart/.ssh" ];

  sops.secrets.bart-password = {
    sopsFile = /${flakeRoot}/secrets/non-infra/bart.pass.secret;
    neededForUsers = true;

    format = "binary";

    mode = "0600";
    owner = "bart";
    group = "bart";
  };

  sops.secrets.rustypaste-auth-tokens = {
    format = "binary";
    sopsFile = /${flakeRoot}/secrets/rustypaste-auth-tokens.vector.secret;
    mode = "0400";
    owner = "bart";
    group = "users";
  };
}
