# A complete NixOS system on a USB drive, built as a raw disk image with systemd-repart.
# Deliberately not an ISO: the port reports squashfs reads as unreliable on this board,
# so the root is a plain ext4 partition. The ESP boots via the removable-media path
# EFI/BOOT/BOOTAA64.EFI, which this firmware accepts from USB.
#
#   nix build .#usb-image   ->  result/nixos-book4-edge-usb.raw.zst
#   zstd -d ... and write it to a USB stick/SSD (8 GB or more); the root grows on first boot.
{
  config,
  lib,
  pkgs,
  modulesPath,
  flakeSelf,
  ...
}:
let
  toplevel = config.system.build.toplevel;
  kernelFile = "${config.boot.kernelPackages.kernel}/${config.system.boot.loader.kernelFile}";
  initrdFile = "${config.system.build.initialRamdisk}/${config.system.boot.loader.initrdFile}";
  dtbFile = "${config.hardware.deviceTree.package}/${config.hardware.deviceTree.name}";
  cmdline = "init=${toplevel}/init ${toString config.boot.kernelParams}";

  loaderConf = pkgs.writeText "loader.conf" ''
    timeout 5
    default nixos-usb.conf
    editor yes
  '';
  entry = pkgs.writeText "nixos-usb.conf" ''
    title   NixOS USB (Galaxy Book4 Edge)
    linux   /EFI/nixos-usb/Image
    initrd  /EFI/nixos-usb/initrd
    devicetree /EFI/nixos-usb/book4-edge.dtb
    options ${cmdline}
  '';
  # Same, minus the DSP drivers: if the box hangs early, this tells you whether a
  # firmware load is the cause (no battery/audio/USB-C in this mode).
  entrySafe = pkgs.writeText "nixos-usb-safe.conf" ''
    title   NixOS USB (safe: no DSPs)
    linux   /EFI/nixos-usb/Image
    initrd  /EFI/nixos-usb/initrd
    devicetree /EFI/nixos-usb/book4-edge.dtb
    options ${cmdline} modprobe.blacklist=qcom_q6v5_pas loglevel=7
  '';

  registration = pkgs.closureInfo { rootPaths = [ toplevel ]; };
in
{
  imports = [ "${modulesPath}/image/repart.nix" ];

  networking.hostName = "book4-usb";
  system.stateVersion = "26.05";

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos-usb";
    fsType = "ext4";
    autoResize = true;
  };
  fileSystems."/boot" = {
    device = "/dev/disk/by-label/BOOK4USB";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
      "nofail"
    ];
  };
  boot.growPartition = true;

  # So `nixos-rebuild switch` works from the stick. canTouchEfiVariables must stay off.
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;

  # Register the store contents with Nix on first boot (as the sd-card images do).
  boot.postBootCommands = ''
    if [ -f /nix-path-registration ]; then
      ${config.nix.package.out}/bin/nix-store --load-db < /nix-path-registration
      touch /etc/NIXOS
      ${config.nix.package.out}/bin/nix-env -p /nix/var/nix/profiles/system --set /run/current-system
      rm -f /nix-path-registration
    fi
  '';

  image.repart = {
    enable = true;
    name = "nixos-book4-edge-usb";
    compression.enable = true;
    partitions = {
      "10-esp" = {
        contents = {
          "/EFI/BOOT/BOOTAA64.EFI".source = "${pkgs.systemd}/lib/systemd/boot/efi/systemd-bootaa64.efi";
          "/loader/loader.conf".source = loaderConf;
          "/loader/entries/nixos-usb.conf".source = entry;
          "/loader/entries/nixos-usb-safe.conf".source = entrySafe;
          "/EFI/nixos-usb/Image".source = kernelFile;
          "/EFI/nixos-usb/initrd".source = initrdFile;
          "/EFI/nixos-usb/book4-edge.dtb".source = dtbFile;
        };
        repartConfig = {
          Type = "esp";
          Format = "vfat";
          Label = "BOOK4USB";
          SizeMinBytes = "1G";
        };
      };
      "20-root" = {
        storePaths = [ toplevel ];
        contents."/nix-path-registration".source = "${registration}/registration";
        repartConfig = {
          Type = "root";
          Format = "ext4";
          Label = "nixos-usb";
          Minimize = "guess";
        };
      };
    };
  };

  # A usable live/installer environment.
  users.users.nixos = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
      "video"
    ];
    initialPassword = "nixos";
  };
  security.sudo.wheelNeedsPassword = false;
  services.getty.autologinUser = "nixos";
  services.openssh.enable = true;

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  # This flake, so you can `nixos-install --flake /etc/book4-flake#book4` from the stick.
  environment.etc."book4-flake".source = flakeSelf.outPath;

  environment.systemPackages = with pkgs; [
    git
    vim
    gptfdisk
    parted
    dosfstools
    e2fsprogs
    btrfs-progs
    cryptsetup
    efibootmgr
    zstd
    htop
    lshw
    alsa-utils
  ];
}
