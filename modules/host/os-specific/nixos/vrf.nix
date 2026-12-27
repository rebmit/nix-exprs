{ lib, ... }:

{ pkgs, nixosConfig, ... }:

let
  vrfs = nixosConfig.networking.vrfs;

  stubAddress = "127.0.2.53";

  vrfType = lib.types.submodule {
    options = {
      table = lib.mkOption {
        type = lib.types.ints.between 1 4294967295;
        description = ''
          Routing table of the VRF.
        '';
      };

      interfaces = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          Interfaces enslaved to this VRF.
        '';
      };

      services = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = ''
          systemd services to run inside this VRF.
        '';
      };
    };
  };

  nsncdServiceConfig = {
    Type = "notify";
    ExecStart = lib.getExe pkgs.nsncd-rebmit;
    Restart = "always";
    User = "nscd";
    Group = "nscd";

    Environment = [
      "LD_LIBRARY_PATH=${nixosConfig.system.nssModules.path}"
      "NSNCD_HANDOFF_TIMEOUT=10"
      "NSNCD_DNS_LISTEN=${stubAddress}:53"
    ];

    AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
    CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
    LockPersonality = true;
    MemoryDenyWriteExecute = true;
    NoNewPrivileges = true;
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
    RemoveIPC = true;
    RestrictAddressFamilies = [
      "AF_INET"
      "AF_INET6"
      "AF_NETLINK"
      "AF_UNIX"
    ];
    RestrictNamespaces = true;
    RestrictRealtime = true;
    RestrictSUIDSGID = true;
    SystemCallArchitectures = "native";
    SystemCallErrorNumber = "EPERM";
    SystemCallFilter = [
      "@system-service"
      "~@privileged"
      "~@resources"
    ];
  };

  nsncdUnitConfig = {
    before = [
      "nss-lookup.target"
      "nss-user-lookup.target"
    ];
    wants = [
      "nss-lookup.target"
      "nss-user-lookup.target"
    ];
    wantedBy = [ "multi-user.target" ];
    requiredBy = [
      "nss-lookup.target"
      "nss-user-lookup.target"
    ];
    restartTriggers = [
      nixosConfig.environment.etc."nsswitch.conf".source
      nixosConfig.environment.etc.hosts.source
      nixosConfig.environment.etc."resolv.conf".source
    ];
  };
in
{
  _.nixos = {
    options.networking.vrfs = lib.mkOption {
      type = lib.types.attrsOf vrfType;
      default = { };
      description = ''
        Virtual routing and forwarding domains. Each VRF gets its own
        routing table, its own nsncd instance and its own DNS stub listener
        (at the same address in every VRF, which is only unambiguous because
        VRF sockets are bound to an l3mdev device).
      '';
    };

    config = lib.mkIf (vrfs != { }) {
      assertions = [
        {
          assertion = nixosConfig.services.resolved.enable;
          message = ''
            networking.vrfs requires systemd-resolved to be enabled as the
            only DNS engine behind the per-VRF nsncd instances.
          '';
        }
        {
          assertion = nixosConfig.networking.useNetworkd;
          message = ''
            networking.vrfs is implemented on top of systemd-networkd, which
            requires networking.useNetworkd.
          '';
        }
      ];

      boot.kernelModules = [ "vrf" ];

      boot.kernel.sysctl = {
        "net.vrf.strict_mode" = 1;
        "net.ipv4.tcp_l3mdev_accept" = 0;
        "net.ipv4.udp_l3mdev_accept" = 0;
        "net.ipv4.raw_l3mdev_accept" = 0;
      };

      networking.firewall.trustedInterfaces = lib.attrNames vrfs;

      environment.etc."nscd.conf".enable = false;

      environment.etc."resolv.conf" = lib.mkForce {
        source = pkgs.writeText "resolv.conf" ''
          nameserver ${stubAddress}
          options edns0
        '';
      };

      services = {
        nscd = {
          enable = true;
          enableNsncd = true;
        };
        resolved.settings.Resolve = {
          DNSStubListener = false;
          LLMNR = false;
          MulticastDNS = false;
        };
      };

      systemd.network.netdevs = lib.mapAttrs' (
        name: vrf:
        lib.nameValuePair "40-${name}" {
          netdevConfig = {
            Kind = "vrf";
            Name = name;
          };
          vrfConfig = {
            Table = vrf.table;
          };
        }
      ) vrfs;

      systemd.network.networks = lib.listToAttrs (
        [
          {
            name = "40-lo";
            value = {
              name = "lo";
              routingPolicyRules = [
                {
                  Priority = 2000;
                  Family = "both";
                  L3MasterDevice = true;
                  Type = "unreachable";
                }
                {
                  Priority = 3000;
                  Family = "both";
                  Table = "local";
                }
              ];
            };
          }
        ]
        ++ lib.concatMap (
          name:
          [
            {
              name = "40-${name}";
              value = {
                name = name;
                address = [
                  "127.0.0.1/8"
                  "${stubAddress}/32"
                  "::1/128"
                ];
              };
            }
          ]
          ++ map (iface: {
            name = "40-${iface}";
            value = {
              name = iface;
              vrf = [ name ];
            };
          }) vrfs.${name}.interfaces
        ) (lib.attrNames vrfs)
      );

      environment.systemPackages = map (
        vrf:
        pkgs.writeShellApplication {
          name = "vrf-run-${vrf}";
          runtimeInputs = [ nixosConfig.systemd.package ];
          text = ''
            systemd-run --pipe --pty \
              --property="BindNetworkInterface=${vrf}" \
              --property="BindPaths=/run/vrfs/${vrf}/nscd:/run/nscd" \
              --same-dir \
              --wait "$@"
          '';
        }
      ) (lib.attrNames vrfs);

      systemd.tmpfiles.settings.nsncd =
        lib.genAttrs ([ "/run/nscd" ] ++ map (vrf: "/run/vrfs/${vrf}/nscd") (lib.attrNames vrfs))
          (_: {
            d = {
              user = "nscd";
              group = "nscd";
              mode = "0755";
            };
          });

      systemd.services = lib.mkMerge (
        [
          {
            nscd = {
              enable = lib.mkForce false;
              wantedBy = lib.mkForce [ ];
              requiredBy = lib.mkForce [ ];
            };

            systemd-resolved.serviceConfig.ExecStart = [
              ""
              "${pkgs.systemd-rebmit}/lib/systemd/systemd-resolved"
            ];

            nsncd-lo = nsncdUnitConfig // {
              description = "Name Service Cache Daemon (nsncd) for the default context";

              serviceConfig = nsncdServiceConfig // {
                BindNetworkInterface = "lo";

                ReadWritePaths = [ "/run/nscd" ];

                Environment = nsncdServiceConfig.Environment ++ [ "SYSTEMD_NSS_RESOLVE_INTERFACE=lo" ];
              };
            };

            vrf-rules = {
              path = [ pkgs.iproute2 ];
              script = ''
                ip -4 rule del pref 0 || true
                ip -6 rule del pref 0 || true
              '';
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
              };
              after = [ "network-pre.target" ];
              before = [ "network.target" ];
              wantedBy = [ "multi-user.target" ];
            };
          }
        ]
        ++ lib.concatMap (vrf: [
          {
            "nsncd-${vrf}" = nsncdUnitConfig // {
              description = "Name Service Cache Daemon (nsncd) for VRF ${vrf}";

              after = [ "sys-subsystem-net-devices-${vrf}.device" ];
              bindsTo = [ "sys-subsystem-net-devices-${vrf}.device" ];

              serviceConfig = nsncdServiceConfig // {
                BindPaths = [ "/run/vrfs/${vrf}/nscd:/run/nscd" ];

                BindNetworkInterface = vrf;

                Environment = nsncdServiceConfig.Environment ++ [ "SYSTEMD_NSS_RESOLVE_INTERFACE=${vrf}" ];
              };
            };
          }
        ]) (lib.attrNames vrfs)
        ++ lib.concatMap (
          vrf:
          map (service: {
            ${service} = {
              after = [ "sys-subsystem-net-devices-${vrf}.device" ];
              bindsTo = [ "sys-subsystem-net-devices-${vrf}.device" ];

              serviceConfig = {
                BindNetworkInterface = vrf;
                BindPaths = [ "/run/vrfs/${vrf}/nscd:/run/nscd" ];
              };
            };
          }) vrfs.${vrf}.services
        ) (lib.attrNames vrfs)
      );
    };
  };
}
