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
  configFile = settingsFormat.generate "caddy.json" cfg.settings;
in
{
  options.services.caddy = {
    enable = lib.mkEnableOption "Caddy web server";

    package = lib.mkPackageOption pkgs "caddy-rebmit" { };

    settings = lib.mkOption {
      type = settingsFormat.type;
      default = { };
      description = ''
        Structured configuration for Caddy to generate a Caddy JSON configuration file.
        See <https://caddyserver.com/docs/json/> for available options.
      '';
    };

    nixos = {
      supplementaryGroups = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          Supplementary groups passed to the Caddy daemon, e.g. to access shared unix sockets of other services.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.system.class == "nixos";
        message = "services.caddy is currently not supported on ${config.system.class}.";
      }
      {
        assertion = config.system.class == "nixos" -> !nixosConfig.services.caddy.enable;
        message = "services.caddy.enable conflicts with the built-in NixOS Caddy module (_.nixos.services.caddy.enable).";
      }
    ];

    services.caddy.settings = {
      admin = {
        disabled = true;
        config.persist = false;
      };
    };

    _.nixos.environment.etc."caddy/config.json".source = configFile;

    _.nixos.system.persistence.state.directories = [ "/var/lib/private/caddy" ];

    _.nixos.systemd.services.caddy = {
      serviceConfig = {
        Type = "notify";
        ExecStart = "${lib.getExe cfg.package} run --config /etc/caddy/config.json";
        ExecReload = "${lib.getExe' pkgs.coreutils "kill"} -SIGUSR1 $MAINPID";
        Restart = "on-failure";
        RestartPreventExitStatus = 1;
        RestartSec = "5s";
        DynamicUser = true;
        SupplementaryGroups = cfg.nixos.supplementaryGroups;
        RuntimeDirectory = [ "caddy" ];
        RuntimeDirectoryMode = "0750";
        StateDirectory = [ "caddy" ];
        StateDirectoryMode = "0750";
        UMask = "0027";
        Environment = [ "XDG_DATA_HOME=%S" ];

        AmbientCapabilities = "";
        CapabilityBoundingSet = "";
        LockPersonality = true;
        MemoryDenyWriteExecute = true;
        PrivateDevices = true;
        PrivateIPC = true;
        PrivateTmp = true;
        ProcSubset = "pid";
        ProtectClock = true;
        ProtectControlGroups = "strict";
        ProtectHome = true;
        ProtectHostname = true;
        ProtectKernelLogs = true;
        ProtectKernelModules = true;
        ProtectKernelTunables = true;
        ProtectProc = "invisible";
        ProtectSystem = "strict";
        RestrictAddressFamilies = [
          "AF_UNIX"
          "AF_INET"
          "AF_INET6"
        ];
        RestrictNamespaces = true;
        RestrictRealtime = true;
        SocketBindDeny = "any";
        SystemCallArchitectures = "native";
        SystemCallErrorNumber = "EPERM";
        SystemCallFilter = [
          "@system-service"
          "~@privileged"
        ];
      };
      reloadTriggers = [ configFile ];
      after = [ "network-online.target" ];
      requires = [ "network-online.target" ];
    };
  };
}
