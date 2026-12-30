{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "masq";
  version = "0.1.0";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rebmit";
    repo = "masq";
    tag = "v${finalAttrs.version}";
    hash = "sha256-I91wtssH04i8y/f+2VORsBarb82VQRBbvDAF88eKFi4=";
  };

  vendorHash = "sha256-AmpMBJGzmglJ5FedUUyUtRjRlBYCoQRpQFRUD62YNi0=";

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];

  passthru = {
    updateScript = nix-update-script { };
  };

  meta = {
    description = "Full-mesh IP overlay over QUIC using MASQUE CONNECT-IP";
    homepage = "https://github.com/rebmit/masq";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ rebmit ];
    platforms = lib.platforms.linux;
    mainProgram = "masq";
  };
})
