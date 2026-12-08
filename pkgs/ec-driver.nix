# ENE KB9058 embedded controller over I2C: battery, AC, temperatures, fan level.
# Binds to `samsung,galaxy-book4-edge-ec` in the board DTS.
#
# Built like nixpkgs' own out-of-tree modules (kernelModuleMakeFlags + modules_install):
# NixOS merges a per-module digest certificate (<module>.ko.cer, made by kmodigest)
# into modules.cer, and a module installed without one breaks that step.
{
  lib,
  stdenv,
  buildPackages,
  kernel,
  kernelModuleMakeFlags,
  book4,
}:
let
  kdir = "${kernel.dev}/lib/modules/${kernel.modDirVersion}/build";
  modDir = "lib/modules/${kernel.modDirVersion}/extra";
in
stdenv.mkDerivation {
  pname = "samsung-galaxybook-ec";
  version = "0-unstable-${kernel.modDirVersion}";
  src = "${book4}/driver/samsung-galaxybook-ec";

  nativeBuildInputs = kernel.moduleBuildDependencies;
  hardeningDisable = [ "pic" ];

  makeFlags = kernelModuleMakeFlags;
  # INSTALL_MOD_STRIP=1 already strips before the digest is appended; a second strip
  # in fixup would cut the signature back off.
  dontStrip = true;

  buildPhase = ''
    runHook preBuild
    make "''${makeFlags[@]}" -C ${kdir} M=$PWD modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    make "''${makeFlags[@]}" -C ${kdir} M=$PWD \
      INSTALL_MOD_PATH=$out INSTALL_MOD_DIR=extra modules_install

    ko=$out/${modDir}/samsung-galaxybook-ec.ko
    [ -e "$ko" ] || { echo "module not installed at $ko" >&2; ls -R $out >&2; exit 1; }
    # modules_install runs kmodigest through cmd_sign; produce the digest by hand if
    # this kernel config skipped that step.
    [ -e "$ko.cer" ] || ${lib.getExe buildPackages.kmodigest} "$ko"
    [ -e "$ko.cer" ] || { echo "no $ko.cer after kmodigest" >&2; ls -la $out/${modDir} >&2; exit 1; }
    runHook postInstall
  '';
}
