# ENE KB9058 embedded controller over I2C: battery, AC, temperatures, fan level.
# Binds to `samsung,galaxy-book4-edge-ec` in the board DTS.
{
  stdenv,
  kernel,
  book4,
}:
stdenv.mkDerivation {
  pname = "samsung-galaxybook-ec";
  version = "0-unstable-${kernel.modDirVersion}";
  src = "${book4}/driver/samsung-galaxybook-ec";

  nativeBuildInputs = kernel.moduleBuildDependencies;
  hardeningDisable = [ "pic" ];

  buildPhase = ''
    runHook preBuild
    make -C ${kernel.dev}/lib/modules/${kernel.modDirVersion}/build \
      M=$PWD \
      ARCH=${stdenv.hostPlatform.linuxArch} \
      CROSS_COMPILE=${stdenv.cc.targetPrefix} \
      modules
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm444 samsung-galaxybook-ec.ko \
      $out/lib/modules/${kernel.modDirVersion}/extra/samsung-galaxybook-ec.ko
    runHook postInstall
  '';
}
