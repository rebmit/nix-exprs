{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "masq";
  version = "0-unstable-2026-12-30";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rebmit";
    repo = "masq";
    rev = "896fb96cc6efcd3d8a9e8df234975660e52830f0";
    hash = "sha256-lgxSohnH62xhlWg73uor/D+CzEVXwN88avmNbFXU92w=";
  };

  vendorHash = "sha256-AmpMBJGzmglJ5FedUUyUtRjRlBYCoQRpQFRUD62YNi0=";

  ldflags = [
    "-s"
    "-w"
  ];

  passthru = {
    updateScript = nix-update-script {
      extraArgs = [
        "--version"
        "branch=master"
      ];
    };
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
