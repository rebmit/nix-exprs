{ lib, ... }:

{
  config,
  pkgs,
  nixosConfig,
  ...
}:

let
  cfg = config.profiles.baseline;
in
{
  options.profiles.baseline = {
    enable = lib.mkEnableOption "baseline host configuration";
  };

  config = lib.mkIf cfg.enable {
    _.darwin = {
      documentation = {
        enable = lib.mkDefault false;
        doc.enable = lib.mkDefault false;
        info.enable = lib.mkDefault false;
        man.enable = lib.mkDefault true;
      };

      nix = {
        channel.enable = false;
        settings = {
          allowed-users = [ "@staff" ];
          builders-use-substitutes = true;
          flake-registry = "";
          experimental-features = [
            "flakes"
            "nix-command"
          ];
          keep-derivations = true;
          keep-going = true;
          keep-outputs = true;
          trusted-users = [ "@admin" ];
          use-registries = true;
        };
      };

      nixpkgs.flake = {
        setNixPath = lib.mkDefault false;
        setFlakeRegistry = lib.mkDefault false;
      };

      system = {
        tools = {
          enable = lib.mkDefault false;
          darwin-version.enable = lib.mkDefault true;
        };
      };
    };

    _.nixos = {
      boot = {
        bcache.enable = lib.mkDefault false;
        kernelPackages = lib.mkDefault pkgs.linuxPackages_latest;
        kernelParams = lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [ "ia32_emulation=0" ];
        kernel.sysctl = {
          "kernel.panic" = 60;
          "net.core.default_qdisc" = "fq";
          "net.ipv4.tcp_congestion_control" = "bbr";
          "net.core.rmem_max" = 7500000;
          "net.core.wmem_max" = 7500000;
        }
        // lib.optionalAttrs nixosConfig.services.zram-generator.enable {
          "vm.swappiness" = 180;
          "vm.watermark_boost_factor" = 0;
          "vm.watermark_scale_factor" = 125;
          "vm.page-cluster" = 0;
        };
        tmp.useTmpfs = lib.mkDefault true;
      };

      documentation = {
        enable = lib.mkDefault true;
        doc.enable = lib.mkDefault false;
        info.enable = lib.mkDefault false;
        man = {
          enable = lib.mkDefault true;
          cache.enable = false;
          man-db.enable = true;
        };
        nixos.enable = lib.mkDefault false;
      };

      environment = {
        defaultPackages = lib.attrValues {
          inherit (pkgs)
            binutils
            fd
            file
            jq
            micro
            openssl
            ripgrep
            rsync
            strace
            ;
        };
        stub-ld.enable = false;
      };

      i18n = {
        defaultLocale = lib.mkDefault "C.UTF-8";
        defaultCharset = lib.mkDefault "UTF-8";
        extraLocales = [
          "en_HK.UTF-8/UTF-8"
          "en_US.UTF-8/UTF-8"
          "zh_CN.UTF-8/UTF-8"
          "zh_HK.UTF-8/UTF-8"
        ];
      };

      networking = {
        nftables.enable = true;
        useNetworkd = true;
      };

      nix = {
        channel.enable = false;
        settings = {
          allowed-users = [ "@users" ];
          auto-allocate-uids = true;
          auto-optimise-store = true;
          builders-use-substitutes = true;
          flake-registry = "";
          experimental-features = [
            "auto-allocate-uids"
            "cgroups"
            "flakes"
            "nix-command"
          ];
          keep-derivations = true;
          keep-going = true;
          keep-outputs = true;
          trusted-users = [ "@wheel" ];
          use-cgroups = true;
          use-registries = true;
          use-xdg-base-directories = true;
        };
      };

      nixpkgs.flake = {
        setNixPath = lib.mkDefault false;
        setFlakeRegistry = lib.mkDefault false;
      };

      programs = {
        fish = {
          enable = true;
          useBabelfish = true;
          generateCompletions = false;
        };
        fuse.enable = lib.mkDefault false;
        git = {
          enable = true;
          lfs.enable = true;
        };
        htop = {
          enable = true;
          settings = {
            show_program_path = false;
            highlight_base_name = true;
            tree_view = true;
            hide_userland_threads = true;
            show_thread_names = true;
            detailed_cpu_time = true;
            show_cpu_frequency = true;
            show_cpu_temperature = true;
          };
        };
        nano.enable = false;
      };

      security = {
        sudo.enable = false;
        sudo-rs = {
          enable = true;
          execWheelOnly = true;
          wheelNeedsPassword = true;
        };
      };

      services = {
        logrotate.enable = lib.mkDefault false;
        lvm.enable = lib.mkDefault false;
        openssh = {
          enableRecommendedAlgorithms = false;
          hostKeys = lib.mkDefault [
            {
              path = "/var/lib/nixos/openssh/ssh_host_ecdsa_key";
              type = "ecdsa-sha2-nistp521";
            }
          ];
          settings = {
            CASignatureAlgorithms = lib.concatStringsSep "," [
              "ecdsa-sha2-nistp521"
              "ecdsa-sha2-nistp384"
            ];
            Ciphers = [
              "chacha20-poly1305@openssh.com"
              "aes256-gcm@openssh.com"
            ];
            ClientAliveInterval = 15;
            ClientAliveCountMax = 4;
            HostKeyAlgorithms = lib.concatStringsSep "," [
              "ecdsa-sha2-nistp521"
              "ecdsa-sha2-nistp521-cert-v01@openssh.com"
              "ecdsa-sha2-nistp384"
              "ecdsa-sha2-nistp384-cert-v01@openssh.com"
            ];
            KbdInteractiveAuthentication = false;
            KexAlgorithms = [
              "mlkem768x25519-sha256"
              "sntrup761x25519-sha512"
              "sntrup761x25519-sha512@openssh.com"
            ];
            Macs = [ "hmac-sha2-512-etm@openssh.com" ];
            PasswordAuthentication = false;
            PermitRootLogin = "prohibit-password";
            PerSourceNetBlockSize = "24:64";
            PubkeyAcceptedAlgorithms = lib.concatStringsSep "," [
              "ecdsa-sha2-nistp521"
              "ecdsa-sha2-nistp521-cert-v01@openssh.com"
              "ecdsa-sha2-nistp384"
              "ecdsa-sha2-nistp384-cert-v01@openssh.com"
            ];
            RequiredRSASize = 4096;
          };
        };
        ntpd-rs = {
          enable = true;
          settings.observability.log-level = "warn";
        };
        timesyncd.enable = false;
        userborn = {
          enable = true;
          passwordFilesLocation = "/var/lib/userborn";
        };
        zram-generator = {
          enable = lib.mkDefault true;
          settings.zram0 = {
            compression-algorithm = "zstd";
            zram-size = "ram / 2";
          };
        };
      };

      system = {
        disableInstallerTools = lib.mkDefault true;
        etc = {
          overlay = {
            enable = true;
            mutable = false;
          };
          machine-id.enable = true;
        };
        nixos-init.enable = true;
        persistence.state.directories = lib.optionals nixosConfig.services.userborn.enable [
          {
            directory = "/var/lib/userborn";
            inInitrd = true;
            user = "root";
            group = "root";
            mode = "0755";
          }
        ];
        tools.nixos-version.enable = lib.mkDefault true;
      };

      time.timeZone = lib.mkDefault "Asia/Hong_Kong";

      users.mutableUsers = false;
    };
  };
}
