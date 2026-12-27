{
  systemd,
  fetchpatch2,
}:

systemd.overrideAttrs (old: {
  patches = (old.patches or [ ]) ++ [
    (fetchpatch2 {
      name = "resolved-vrf.patch";
      url = "https://github.com/rebmit/systemd/commit/c8073ca40c94081388f63b6a8d5520b19865d7ce.patch?full_index=1";
      hash = "sha256-y0n6Fy/QyWtyXYoNuiFHa1hKau0eElsD2lSER08RDdY=";
    })
  ];
})
