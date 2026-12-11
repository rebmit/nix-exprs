{ lib, ... }:

{
  config,
  pkgs,
  nixosConfig,
  ...
}:

let
  cfg = config.services.caddy;

  settingsFormat = pkgs.formats.json { };
in
{
  options.services.caddy.http = {
    routes = lib.mkOption {
      type = lib.types.lazyAttrsOf settingsFormat.type;
      default = { };
      description = ''
        HTTP routes for the default server, ordered lexicographically by attribute name.
        See <https://caddyserver.com/docs/json/apps/http/servers/routes/> for available options.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.caddy.settings.apps.http = {
      grace_period = "1s";

      servers.default = {
        automatic_https.disable_redirects = true;
        routes = lib.attrValues cfg.http.routes;
        listen = [
          "fdname/${nixosConfig.systemd.sockets.caddy-h2.name}"
          "fdgramname/${nixosConfig.systemd.sockets.caddy-h3.name}"
        ];
        listen_protocols = [
          [
            "h1"
            "h2"
          ]
          [ "h3" ]
        ];
        strict_sni_host = true;
        tls_connection_policies = lib.mkAfter [ { protocol_min = "tls1.3"; } ];
      };
    };

    _.nixos.networking.firewall = {
      allowedTCPPorts = [ 443 ];
      allowedUDPPorts = [ 443 ];
    };

    _.nixos.systemd.sockets = {
      caddy-h2 = {
        socketConfig = {
          ListenStream = [ "443" ];
          Service = nixosConfig.systemd.services.caddy.name;
        };
        before = [ nixosConfig.systemd.services.caddy.name ];
        requiredBy = [ nixosConfig.systemd.services.caddy.name ];
        wantedBy = [ "sockets.target" ];
      };

      caddy-h3 = {
        socketConfig = {
          ListenDatagram = [ "443" ];
          Service = nixosConfig.systemd.services.caddy.name;
        };
        before = [ nixosConfig.systemd.services.caddy.name ];
        requiredBy = [ nixosConfig.systemd.services.caddy.name ];
        wantedBy = [ "sockets.target" ];
      };
    };
  };
}
