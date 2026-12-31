{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "masq";
  version = "0.2.0";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rebmit";
    repo = "masq";
    tag = "v${finalAttrs.version}";
    hash = "sha256-8sFVIysD3O5TpHu5XbIMnGVmjrPiySGEk4JWucnTVbM=";
  };

  vendorHash = "sha256-iViqQmTsba8NV5KlHD/SXyVCEdUhbp9WNRLYyXOvDlg=";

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
