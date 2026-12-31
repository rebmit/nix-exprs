{
  lib,
  buildGoModule,
  fetchFromGitHub,
  nix-update-script,
}:

buildGoModule (finalAttrs: {
  pname = "ds-updater";
  version = "0.1.0";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "rebmit";
    repo = "ds-updater";
    tag = "v${finalAttrs.version}";
    hash = "sha256-E+tKTs8NId74NjvnuZZgqW53CwM9+tITTxGEMD1D6WY=";
  };

  vendorHash = "sha256-QeWmaUR1mWH5UA5p/TjnL/ToJIOsA0If8SG6A0GkigM=";

  ldflags = [
    "-s"
    "-w"
    "-X main.version=${finalAttrs.version}"
  ];

  passthru = {
    updateScript = nix-update-script { };
  };

  meta = {
    description = "Stateless DNSSEC DS record updater";
    homepage = "https://github.com/rebmit/ds-updater";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ rebmit ];
    platforms = lib.platforms.unix;
    mainProgram = "ds-updater";
  };
})
