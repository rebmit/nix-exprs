{ lib, ... }:

{ config, ... }:

let
  cfg = config.services.caddy;
in
{
  options.services.caddy.tls = {
    automate = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Hostnames to manage certificates for even though no HTTP route matches them.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.caddy.settings.apps.tls = {
      certificates.automate = cfg.tls.automate;

      automation.policies = lib.mkAfter [
        {
          disable_ocsp_stapling = true;
          key_type = "p384";
          issuers = [
            {
              module = "acme";
              profile = "shortlived";
              challenges = {
                http.disabled = true;
              };
            }
          ];
        }
      ];
    };
  };
}
