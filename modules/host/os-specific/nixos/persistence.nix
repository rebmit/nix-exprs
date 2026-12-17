{ lib, ... }:

{ pkgs, nixosConfig, ... }:

let
  nixosCfg = nixosConfig.system.persistence;

  normalizePath = p: lib.removeSuffix "/" p;
  rootPath = "/persist";

  parentSegments =
    path:
    let
      parts = lib.filter (p: p != "") (lib.splitString "/" path);
      prefixes = builtins.foldl' (
        acc: part: if acc == [ ] then [ part ] else acc ++ [ "${lib.last acc}/${part}" ]
      ) [ ] parts;
    in
    if prefixes == [ ] then [ ] else lib.init prefixes;

  dirType =
    {
      defaultUser,
      defaultGroup,
      defaultMode,
    }:
    lib.types.coercedTo lib.types.str (directory: { inherit directory; }) (
      lib.types.submodule {
        options = {
          directory = lib.mkOption {
            type = lib.types.str;
            description = ''
              Path of the directory to persist.
            '';
          };

          inInitrd = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = ''
              Whether to bind-mount this directory during initrd (before switch-root),
              for early-boot state such as `/var/lib/nixos` and `/var/lib/userborn`.
            '';
          };

          user = lib.mkOption {
            type = lib.types.str;
            default = defaultUser;
            description = ''
              Owner user in `tmpfiles.d(5)` syntax (`-` leaves existing ownership unchanged).
            '';
          };

          group = lib.mkOption {
            type = lib.types.str;
            default = defaultGroup;
            description = ''
              Owner group in `tmpfiles.d(5)` syntax (`-` leaves existing group unchanged).
            '';
          };

          mode = lib.mkOption {
            type = lib.types.str;
            default = defaultMode;
            description = ''
              Directory mode in `tmpfiles.d(5)` syntax (`-` leaves existing mode unchanged).
            '';
          };
        };
      }
    );

  userType = lib.types.submodule (
    { name, ... }:
    {
      options = {
        directories = lib.mkOption {
          type = lib.types.listOf (dirType {
            defaultUser = name;
            defaultGroup = nixosConfig.users.users.${name}.group;
            defaultMode = "0700";
          });
          default = [ ];
          description = ''
            Directories relative to the user's home directory to persist.
          '';
        };
      };
    }
  );

  mkBucketOption = bucket: description: {
    directories = lib.mkOption {
      type = lib.types.listOf (dirType {
        defaultUser = "-";
        defaultGroup = "-";
        defaultMode = "-";
      });
      default = [ ];
      description = ''
        System directories persisted under `${rootPath}/${bucket}` (${description}).
      '';
    };

    users = lib.mkOption {
      type = lib.types.lazyAttrsOf userType;
      default = { };
      description = ''
        Per-user home directories persisted under `${rootPath}/${bucket}` (${description}).
      '';
    };
  };

  expandBucket =
    bucket: bcfg:
    let
      sysDirs = map (
        d:
        d
        // {
          inherit bucket;
          directory = normalizePath d.directory;
          kind = "mount";
        }
      ) bcfg.directories;

      userEntries = lib.concatLists (
        lib.mapAttrsToList (
          username: ucfg:
          let
            home = nixosConfig.users.users.${username}.home;
            homeMode = nixosConfig.users.users.${username}.homeMode;
            group = nixosConfig.users.users.${username}.group;
            userDirs = map (
              d:
              d
              // {
                inherit bucket;
                directory = "${home}/${lib.removePrefix "/" (normalizePath d.directory)}";
                kind = "mount";
              }
            ) ucfg.directories;

            mkIntermediates =
              inInitrd:
              let
                rels = map (d: lib.removePrefix "/" (normalizePath d.directory)) (
                  lib.filter (d: d.inInitrd == inInitrd) ucfg.directories
                );
                parents = lib.unique (lib.filter (p: !(lib.elem p rels)) (lib.concatMap parentSegments rels));
              in
              map (rel: {
                inherit bucket inInitrd;
                directory = "${home}/${rel}";
                user = username;
                group = group;
                mode = "0700";
                kind = "intermediate";
              }) parents
              ++ lib.optional (rels != [ ]) {
                inherit bucket inInitrd;
                directory = home;
                user = username;
                group = group;
                mode = homeMode;
                kind = "home";
              };
          in
          userDirs ++ mkIntermediates true ++ mkIntermediates false
        ) bcfg.users
      );
    in
    sysDirs ++ userEntries;

  allEntries =
    expandBucket "cache" nixosCfg.cache
    ++ expandBucket "data" nixosCfg.data
    ++ expandBucket "state" nixosCfg.state;

  mountEntries = lib.filter (e: e.kind == "mount") allEntries;

  mkRule =
    path: mode: user: group:
    "'d' '${path}' '${mode}' '${user}' '${group}' '-'\n";

  mkTmpfilesContent =
    forInitrd:
    let
      prefix = if forInitrd then "/sysroot" else "";
      entries = lib.filter (e: e.inInitrd == forInitrd) allEntries;
      needsPrivate = lib.any (e: lib.hasPrefix "/var/lib/private/" e.directory) entries;
    in
    lib.concatStrings (
      lib.optional needsPrivate (mkRule "${prefix}/var/lib/private" "0700" "root" "root")
      ++ lib.concatMap (
        e:
        let
          persistent = "${prefix}${rootPath}/${e.bucket}${e.directory}";
          volatile = "${prefix}${e.directory}";
        in
        [ (mkRule persistent e.mode e.user e.group) ]
        ++ lib.optional (e.kind != "home") (mkRule volatile e.mode e.user e.group)
      ) entries
    );

  mkMountUnit =
    forInitrd: e:
    let
      prefix = if forInitrd then "/sysroot" else "";
      target = if forInitrd then "initrd-persistence.target" else "persistence.target";
    in
    {
      what = "${prefix}${rootPath}/${e.bucket}${e.directory}";
      where = "${prefix}${e.directory}";
      options = if forInitrd then "bind,X-fstrim.notrim,x-initrd.mount" else "bind,X-fstrim.notrim";
      unitConfig.DefaultDependencies = false;
      conflicts = [ "umount.target" ];
      before = [
        (if forInitrd then "systemd-tmpfiles-setup-sysroot.service" else "systemd-tmpfiles-setup.service")
        target
      ];
      after = [ "systemd-tmpfiles-setup-persistence.service" ];
      wantedBy = [ target ];
    };

  configPathSuffix = "persistence.conf";
  configPath = "/etc/${configPathSuffix}";
  initrdConfFile = pkgs.writeText "persistence-initrd.conf" (mkTmpfilesContent true);
  regularConfFile = pkgs.writeText "persistence.conf" (mkTmpfilesContent false);

  mkRegularTmpfilesService = onBoot: {
    unitConfig = {
      DefaultDependencies = false;
      RefuseManualStop = onBoot;
      RequiresMountsFor = [
        "${rootPath}/cache"
        "${rootPath}/data"
        "${rootPath}/state"
      ];
    };
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = "systemd-tmpfiles --create --remove ${lib.optionalString onBoot "--boot "}${configPath}";
      SuccessExitStatus = "DATAERR CANTCREAT";
    };
    conflicts = [ "shutdown.target" ] ++ lib.optionals onBoot [ "initrd-switch-root.target" ];
    before = [
      "shutdown.target"
    ]
    ++ lib.optionals onBoot [
      "sysinit.target"
      "initrd-switch-root.target"
      "systemd-tmpfiles-setup.service"
      "persistence.target"
    ]
    ++ lib.optionals (!onBoot) [
      "sysinit-reactivation.target"
      "systemd-tmpfiles-resetup.service"
    ];
    after = [
      "systemd-sysusers.service"
      "systemd-journald.service"
    ];
    restartTriggers = lib.optionals (!onBoot) [ regularConfFile ];
    wantedBy = lib.optionals onBoot [ "persistence.target" ];
    requiredBy = lib.optionals (!onBoot) [ "sysinit-reactivation.target" ];
  };

  bucketMountPoint =
    b:
    if nixosConfig.fileSystems ? "${rootPath}/${b}" then
      "${rootPath}/${b}"
    else if nixosConfig.fileSystems ? ${rootPath} then
      rootPath
    else
      null;

  missingBucketMounts = lib.filter (b: bucketMountPoint b == null) (
    lib.unique (map (e: e.bucket) mountEntries)
  );
  missingNeededForBoot = lib.filter (
    b:
    let
      mp = bucketMountPoint b;
    in
    mp != null && !nixosConfig.fileSystems.${mp}.neededForBoot
  ) (lib.unique (map (e: e.bucket) (lib.filter (e: e.inInitrd) mountEntries)));
  invalidPaths = lib.filter (e: !lib.hasPrefix "/" e.directory || e.directory == "") mountEntries;
  duplicateDirs = lib.attrNames (
    lib.filterAttrs (_: list: lib.length list > 1) (lib.groupBy (e: e.directory) mountEntries)
  );
in
{
  _.nixos = {
    options.system.persistence = {
      enable = lib.mkEnableOption "the persistence module";

      cache = mkBucketOption "cache" "non-essential (cached) data";
      data = mkBucketOption "data" "important, portable data files";
      state = mkBucketOption "state" "state data that should persist across reboots, but is not important or portable enough for data";
    };

    config = lib.mkIf nixosCfg.enable {
      assertions = [
        {
          assertion = missingBucketMounts == [ ];
          message = "system.persistence requires fileSystems.\"${rootPath}\" or per-bucket mounts for: ${toString missingBucketMounts}";
        }
        {
          assertion = missingNeededForBoot == [ ];
          message = "system.persistence has inInitrd entries requiring neededForBoot = true on the mount for: ${toString missingNeededForBoot}";
        }
        {
          assertion = invalidPaths == [ ];
          message = "system.persistence contains invalid directory paths: ${
            toString (map (e: e.directory) invalidPaths)
          }";
        }
        {
          assertion = duplicateDirs == [ ];
          message = "system.persistence contains duplicate target directories across buckets: ${toString duplicateDirs}";
        }
      ];

      system.persistence = {
        cache.directories = [ "/var/tmp" ];
        state.directories = [
          {
            directory = "/var/lib/nixos";
            inInitrd = true;
            user = "root";
            group = "root";
            mode = "0755";
          }
          "/var/lib/systemd"
          "/var/log/journal"
        ];
      };

      boot.initrd.systemd = {
        targets.initrd-persistence = {
          description = "Initrd Persistence Mounts";
          before = [ "initrd.target" ];
          wantedBy = [ "initrd.target" ];
        };
        contents.${configPath}.source = initrdConfFile;
        mounts = map (mkMountUnit true) (lib.filter (e: e.inInitrd) mountEntries);
        services.systemd-tmpfiles-setup-persistence = {
          unitConfig = {
            DefaultDependencies = false;
            RefuseManualStop = true;
            RequiresMountsFor = [
              "/sysroot/etc"
              "/sysroot${rootPath}/cache"
              "/sysroot${rootPath}/data"
              "/sysroot${rootPath}/state"
            ];
          };
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            ExecStart = "systemd-tmpfiles --create --remove --boot ${configPath}";
            SuccessExitStatus = "DATAERR CANTCREAT";
          };
          conflicts = [
            "shutdown.target"
            "initrd-switch-root.target"
          ];
          before = [
            "initrd.target"
            "shutdown.target"
            "initrd-switch-root.target"
            "systemd-tmpfiles-setup-sysroot.service"
            "initrd-persistence.target"
          ];
          wantedBy = [ "initrd-persistence.target" ];
        };
      };

      systemd = {
        targets.persistence = {
          description = "Persistence Mounts";
          before = [ "sysinit.target" ];
          wantedBy = [ "sysinit.target" ];
        };
        mounts = map (mkMountUnit false) (lib.filter (e: !e.inInitrd) mountEntries);
        services = {
          systemd-tmpfiles-setup-persistence = mkRegularTmpfilesService true;
          systemd-tmpfiles-resetup-persistence = mkRegularTmpfilesService false;
        };
      };

      environment.etc.${configPathSuffix}.source = regularConfFile;
    };
  };
}
