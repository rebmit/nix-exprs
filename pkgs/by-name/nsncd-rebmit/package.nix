{
  lib,
  rustPlatform,
  fetchFromGitHub,
  nix-update-script,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "nsncd";
  version = "1.6.0-unstable-2026-12-23";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rebmit";
    repo = "nsncd";
    rev = "3fbca085e03db9ab882bd2bd12f660cee37a203b";
    hash = "sha256-vRONEL38rpIIH66Qb7UB8LggpBTdHNZOypYMZ+kA01U=";
  };

  cargoHash = "sha256-o2sLJ86VvNdMheWCXOzis111CwlnXRvhdSqW3v0FJmo=";

  checkFlags = [
    # Relies on the test environment to be able to resolve "localhost"
    # on IPv4. That's not the case in the Nix sandbox somehow. Works
    # when running cargo test impurely on a (NixOS|Debian) machine.
    "--skip=ffi::test_gethostbyname2_r"

    # Relies on /etc/services to be present?
    "--skip=handlers::test::test_handle_getservbyname_name"
    "--skip=handlers::test::test_handle_getservbyname_name_proto"
    "--skip=handlers::test::test_handle_getservbyport_port"
    "--skip=handlers::test::test_handle_getservbyport_port_proto"
    "--skip=handlers::test::test_handle_getservbyport_port_proto_aliases"
  ];

  passthru = {
    updateScript = nix-update-script {
      extraArgs = [
        "--version"
        "branch=main"
      ];
    };
  };

  meta = {
    description = "Name service non-caching daemon";
    longDescription = ''
      nsncd is a nscd-compatible daemon that proxies lookups, without caching,
      extended with an optional per-interface DNS stub listener backed by
      systemd-resolved.
    '';
    homepage = "https://github.com/rebmit/nsncd";
    license = lib.licenses.asl20;
    maintainers = with lib.maintainers; [ rebmit ];
    mainProgram = "nsncd";
    platforms = lib.platforms.linux;
  };
})
