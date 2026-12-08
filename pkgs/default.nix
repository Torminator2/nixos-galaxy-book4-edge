{
  lib,
  callPackage,
  linuxPackagesFor,
  runCommand,
  book4,
  linux-src,
}:
let
  kernelBits = callPackage ./kernel.nix { inherit book4 linux-src; };
in
rec {
  inherit (kernelBits) kernel kernelConfig;

  kernelPackages = (linuxPackagesFor kernel).extend (
    kfinal: _kprev: {
      samsung-galaxybook-ec = kfinal.callPackage ./ec-driver.nix { inherit book4; };
    }
  );

  # Samsung-signed DSP / GPU firmware for this board, from a directory holding
  # qcadsp8380.mbn, adsp_dtbs.elf, qccdsp8380.mbn, cdsp_dtbs.elf, qcdxkmsucpurwa.mbn (+ *.jsn).
  mkFirmware =
    src:
    runCommand "book4-edge-np750xqa-firmware" { } ''
      d=$out/lib/firmware/qcom/x1p42100/SAMSUNG/NP750XQA
      mkdir -p $d
      cp -r --no-preserve=mode ${src}/. $d/
      for f in qcadsp8380.mbn adsp_dtbs.elf qccdsp8380.mbn cdsp_dtbs.elf qcdxkmsucpurwa.mbn; do
        [ -e "$d/$f" ] || { echo "firmware source is missing $f" >&2; exit 1; }
      done
    '';

  # Default: the set the community port verified on this board.
  firmware = mkFirmware "${book4}/firmware/qcom/x1p42100/SAMSUNG/NP750XQA";

  ath12kBoard = callPackage ./ath12k-board.nix { inherit book4; };
  pdCharge = callPackage ./pd-charge.nix { inherit book4; };
  ucm = callPackage ./ucm.nix { inherit book4; };
}
