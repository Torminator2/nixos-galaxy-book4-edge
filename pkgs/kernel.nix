# Kernel for the Galaxy Book4 Edge 15.6 (NP750XQA): the community port's base tree,
# its four patches and its full .config, with three NixOS-motivated tweaks.
{
  lib,
  stdenv,
  buildPackages,
  linuxManualConfig,
  bison,
  flex,
  perl,
  bc,
  book4,
  linux-src,
}:
let
  # VERSION/PATCHLEVEL/SUBLEVEL/EXTRAVERSION sit in the first lines of the top Makefile.
  # Match line by line: a regex over the whole 70 KB file can overflow std::regex.
  makefileHead = lib.take 12 (lib.splitString "\n" (builtins.readFile "${linux-src}/Makefile"));
  mkVar =
    name:
    let
      hits = lib.filter (m: m != null) (map (builtins.match "${name} =[ \t]*(.*)") makefileHead);
    in
    if hits == [ ] then "" else lib.trim (lib.head (lib.head hits));

  version = "${mkVar "VERSION"}.${mkVar "PATCHLEVEL"}.${mkVar "SUBLEVEL"}";
  # LOCALVERSION is forced empty below, so the module dir is just the Makefile version.
  modDirVersion = version + mkVar "EXTRAVERSION";

  kernelPatches =
    map
      (name: {
        inherit name;
        patch = "${book4}/patches/${name}.patch";
      })
      [
        "0001-drm-panel-panel-edp-add-KDB-KD156N2030A03-0x0526"
        "0002-media-i2c-ov02c10-invert-HFLIP-for-the-rotated-Book4"
        "0003-arm64-dts-qcom-add-Samsung-Galaxy-Book4-Edge-15.6-NP"
        "0004-mm-page_alloc-never-count-more-free-CMA-than-the-zone"
      ];

  # The port's config, run through olddefconfig with nixpkgs' own compiler so that
  # `make oldconfig` inside the kernel build never has a question to ask.
  kernelConfig = stdenv.mkDerivation {
    pname = "linux-book4-edge-config";
    inherit version;
    src = linux-src;
    patches = map (p: p.patch) kernelPatches;

    depsBuildBuild = [ buildPackages.stdenv.cc ];
    nativeBuildInputs = [
      bison
      flex
      perl
      bc
    ];

    dontConfigure = true;
    buildPhase = ''
      runHook preBuild
      patchShebangs scripts
      install -m644 ${book4}/config/book4-edge.config .config
      # - LOCALVERSION: NixOS needs a predictable module directory name.
      # - DM_CRYPT/XTS: the port's config has no LUKS support; NixOS installs often want it.
      # - DEBUG_INFO off: DWARF for 1300 modules roughly doubles build time and needs
      #   15+ GB of scratch space, and nothing here uses it.
      scripts/config --file .config \
        --set-str LOCALVERSION "" \
        --disable LOCALVERSION_AUTO \
        --module DM_CRYPT \
        --module CRYPTO_XTS \
        --module CRYPTO_USER_API_SKCIPHER \
        --disable DEBUG_INFO_DWARF_TOOLCHAIN_DEFAULT \
        --enable DEBUG_INFO_NONE
      make ARCH=${stdenv.hostPlatform.linuxArch} \
        CROSS_COMPILE=${stdenv.cc.targetPrefix} \
        HOSTCC=${buildPackages.stdenv.cc.targetPrefix}cc \
        olddefconfig
      grep -qx 'CONFIG_LOCALVERSION=""' .config
      grep -qx 'CONFIG_DM_CRYPT=m' .config
      grep -qx 'CONFIG_DEBUG_INFO_NONE=y' .config
      runHook postBuild
    '';
    installPhase = ''
      cp .config $out
    '';
  };

  kernel = linuxManualConfig {
    inherit
      version
      modDirVersion
      kernelPatches
      ;
    src = linux-src;
    configfile = kernelConfig;
    # Reads the generated .config at evaluation time so NixOS can check required options.
    allowImportFromDerivation = true;
    # NixOS modules key off these instead of reading the config. The port's config has
    # CONFIG_EFI_STUB=y; systemd-boot refuses kernels without this flag.
    features = {
      efiBootStub = true;
    };
    extraMeta.platforms = [ "aarch64-linux" ];
  };
in
{
  inherit kernel kernelConfig;
}
