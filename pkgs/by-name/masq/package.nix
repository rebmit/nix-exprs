{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "masq";
  version = "0-unstable-2026-12-29";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rebmit";
    repo = "masq";
    rev = "639e1569fb562f491577539a6e1a469af6498bd1";
    hash = "sha256-2EDrxVGkY9r1WFFXwawr/4rvW7Ka8zJfJ9A4nUOBjJ8=";
  };

  vendorHash = "sha256-lUgRPeG3vtOoGLaMBZ0zXhskxr2LEdu8a7SR3JtkMWc=";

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
