{ lib, ... }:

{ pkgs, nixosConfig, ... }:

let
  nixosCfg = nixosConfig.system.etc.machine-id;

  path = "/var/lib/nixos/machine-id";
in
{
  _.nixos = {
    options.system.etc.machine-id = {
      enable = lib.mkEnableOption "persistent machine-id under immutable /etc";
    };

    config = lib.mkIf nixosCfg.enable {
      environment.etc."machine-id" = {
        source = path;
        mode = "direct-symlink";
      };

      boot.initrd.systemd.tmpfiles.settings.machine-id = {
        "/sysroot${path}".f = {
          user = "root";
          group = "root";
          mode = "0444";
          argument = "uninitialized";
        };
      };

      systemd.services.systemd-machine-id-commit = {
        unitConfig.ConditionPathIsMountPoint = [
          ""
          path
        ];
        serviceConfig.ExecStart = [
          ""
          (lib.getExe (
            pkgs.writeShellApplication {
              name = "machine-id-commit";
              runtimeInputs = with pkgs; [
                bash
                coreutils
                util-linux
              ];
              text = ''
                MACHINE_ID=$(/run/current-system/systemd/bin/systemd-id128 machine-id)
                export MACHINE_ID
                unshare --mount --propagation slave bash ${pkgs.writeShellScript "machine-id-commit-inner" ''
                  umount ${lib.escapeShellArg path}
                  printf '%s\n' "$MACHINE_ID" > ${lib.escapeShellArg path}
                ''}
                umount ${lib.escapeShellArg path}
              '';
            }
          ))
        ];
      };
    };
  };
}
