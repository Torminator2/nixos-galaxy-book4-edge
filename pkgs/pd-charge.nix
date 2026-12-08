# USB-C charging daemon. On this board Windows' EmuEc.sys drives the S2MM006 PD
# controller and ISL9241 charger; without this the laptop trickle-charges at ~300 mA.
{
  lib,
  stdenvNoCC,
  makeWrapper,
  bash,
  i2c-tools,
  coreutils,
  bc,
  kmod,
  book4,
}:
stdenvNoCC.mkDerivation {
  pname = "book4-pd-charge";
  version = "0-unstable";
  src = "${book4}/userspace/charging";

  nativeBuildInputs = [ makeWrapper ];
  buildInputs = [ bash ];
  dontBuild = true;

  installPhase = ''
    runHook preInstall
    install -Dm755 book4-pd-charge $out/bin/book4-pd-charge
    wrapProgram $out/bin/book4-pd-charge \
      --prefix PATH : ${
        lib.makeBinPath [
          i2c-tools
          coreutils
          bc
          kmod
        ]
      }
    runHook postInstall
  '';

  meta.mainProgram = "book4-pd-charge";
}
