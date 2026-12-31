{
  pkgs,
  lib,
  config,
  ...
}:

let
  inherit (lib)
    # keep-sorted start
    any
    mkIf
    optional
    optionalAttrs
    # keep-sorted end
    ;

  isVM = any (mod: mod == "xen-blkfront" || mod == "virtio_console") config.boot.initrd.kernelModules;
  hasNvme = any (m: m == "nvme") config.boot.initrd.availableKernelModules;

  supportsFs = fs: config.boot.supportedFilesystems.${fs} or false;
in
{
  systemd.services.telegraf.path = optional (!isVM && hasNvme) pkgs.nvme-cli;

  services.telegraf = {
    enable = true;
    extraConfig = {
      agent.interval = "60s";
      inputs = {
        system = { };
        mem = { };
        swap = { };
        disk.tagdrop = {
          fstype = [
            "tmpfs"
            "ramfs"
            "devtmpfs"
            "devfs"
            "iso9660"
            "overlay"
            "aufs"
            "squashfs"
            "efivarfs"
          ];
          device = [
            "rpc_pipefs"
            "lxcfs"
            "nsfs"
            "borgfs"
          ];
        };
        diskio = { };
        internal = { };
        kernel_vmstat = { };
        nginx.urls = mkIf config.services.nginx.statusPage [ "http://localhost/nginx_status" ];
        smart = mkIf (!isVM) { path_smartctl = "/run/wrappers/bin/smartctl-telegraf"; };
        file = [
          {
            data_format = "influx";
            file_tag = "name";
            files = [ "/var/log/telegraf/*" ];
          }
        ]
        ++ optional (supportsFs "ext4") {
          name_override = "ext4_errors";
          files = [ "/sys/fs/ext4/*/errors_count" ];
          data_format = "value";
        };
        exec = [
          {
            commands = [
              (pkgs.writeShellScript "ipv6-dad-check" ''
                ${pkgs.iproute2}/bin/ip --json addr | \
                ${pkgs.jq}/bin/jq -r 'map(.addr_info) | flatten(1) | map(select(.dadfailed == true)) | map(.local) | @text "ipv6_dad_failures count=\(length)i"'
              '')
            ];
            data_format = "influx";
          }
        ];
        systemd_units = { };
        zfs = {
          poolMetrics = true;
        };
      }
      // optionalAttrs config.boot.swraid.enable { mdstat = { }; };
      outputs.prometheus_client = {
        listen = ":9273";
        metric_version = 2;
      };
    };
  };

  security.wrappers.smartctl-telegraf = mkIf (!isVM) {
    owner = "telegraf";
    group = "telegraf";
    capabilities = "cap_sys_admin,cap_dac_override,cap_sys_rawio+ep";
    source = "${pkgs.smartmontools}/bin/smartctl";
  };

  systemd.tmpfiles.rules = [ "f /var/log/telegraf/dummy 0444 root root - -" ];
}
