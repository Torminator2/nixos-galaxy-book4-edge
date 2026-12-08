# ENE KB9058 embedded controller over I2C: battery, AC, temperatures, fan level.
# Binds to `samsung,galaxy-book4-edge-ec` in the board DTS.
#
# NixOS merges a per-module digest certificate (<module>.ko.cer, made by kmodigest)
# into modules.cer; a module installed without one breaks that step. nixpkgs'
# kernelModuleMakeFlags would do this through modules_install, but with this
# driver's bare Kbuild makefile they make gcc fail ("input file is the same as
# output file"), so build plainly and run kmodigest the way cmd_sign would.
{
  lib,
  stdenv,
  buildPackages,
  kernel,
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
  # Stripped explicitly below, before the digest is appended.
  dontStrip = true;

  buildPhase = ''
    runHook preBuild
    make -C ${kdir} \
      M=$PWD \
      ARCH=${stdenv.hostPlatform.linuxArch} \
      CROSS_COMPILE=${stdenv.cc.targetPrefix} \
      modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    ko=$out/${modDir}/samsung-galaxybook-ec.ko
    install -Dm644 samsung-galaxybook-ec.ko "$ko"
    ${stdenv.cc.targetPrefix}strip --strip-debug "$ko"
    ${lib.getExe buildPackages.kmodigest} "$ko"
    [ -e "$ko.cer" ] || { echo "kmodigest left no $ko.cer" >&2; ls -la $out/${modDir} >&2; exit 1; }
    chmod 444 "$ko"
    runHook postInstall
  '';
}
