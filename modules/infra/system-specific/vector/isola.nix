{
  inputs,
  inputs',
  ...
}:

{
  imports = [ inputs.software-systems-project.nixosModules.isola-server ];

  services.isola-server = {
    enable = true;
    package = inputs'.software-systems-project.packages.isola-server;
  };

  networking.firewall.allowedTCPPorts = [ 4444 ];

  # systemd.sockets.isola-proxy = {
  #   description = "Temporary TCP listener for the Isola Server over WireGuard";
  #   wantedBy = [ "sockets.target" ];
  #   listenStreams = [ "0.0.0.0:4444" ];
  #   socketConfig = {
  #     # BindToDevice = config.infra.wireguard.interface;
  #     FreeBind = true;
  #   };
  # };

  # systemd.services.isola-proxy = {
  #   description = "Temporary TCP listener for the Isola Server over WireGuard";
  #   requires = [ "isola-proxy.socket" ];
  #   after = [ "isola-proxy.socket" ];
  #   serviceConfig = {
  #     ExecStart = "${pkgs.systemd}/lib/systemd/systemd-socket-proxyd ${wireguard.primaryIpOf "bart-pc"}:4444";
  #     DynamicUser = true;
  #     PrivateTmp = true;
  #   };
  # };
}
