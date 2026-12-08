# Filesystems for the internal-disk install. The labels match the partitioning commands
# in INSTALL.md; only the Windows ESP needs its UUID filled in
# (`lsblk -o NAME,FSTYPE,UUID,LABEL /dev/sda` on the USB system: the 290 MB vfat one).
# Alternatively replace this file with `nixos-generate-config --show-hardware-config`.
{ lib, ... }:
{
  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };

  fileSystems."/boot" = {
    device = "/dev/disk/by-label/XBOOTLDR";
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  fileSystems."/efi" = {
    device = "/dev/disk/by-uuid/XXXX-XXXX"; # <-- Windows ESP
    fsType = "vfat";
    options = [
      "fmask=0077"
      "dmask=0077"
    ];
  };

  swapDevices = [ ];
  nixpkgs.hostPlatform = lib.mkDefault "aarch64-linux";
}
