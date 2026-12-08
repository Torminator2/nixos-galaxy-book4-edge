# The installed system on the internal UFS disk, next to Windows.
# Layout (see INSTALL.md): Windows' own ESP at /efi (systemd-boot binary only, it is
# just 290 MB), a new 2 GB XBOOTLDR partition at /boot (kernels, initrds, DTBs), root.
{
  lib,
  pkgs,
  ...
}:
{
  imports = [ ./hardware-configuration.nix ];

  hardware.book4-edge = {
    # Take it from Windows: Device Manager > Bluetooth adapter > Advanced (or the
    # SWD\RADIO\BLUETOOTH_xxxxxxxxxxxx device ID). Kept out of the public repo.
    # bluetoothAddress = "XX:XX:XX:XX:XX:XX";
    # After the first boot: `cat /proc/asound/cards`, copy the long name (2nd line) here.
    # audio.cardLongName = "...-NP750XQA_KB2xx";
    # To use the firmware you extracted from your own Windows install instead of the
    # community-verified set, keep the firmware/ folder next to flake.nix and:
    # firmwareSource = ../../firmware/qcom/x1p42100/SAMSUNG/NP750XQA;
  };

  boot.loader.systemd-boot = {
    enable = true;
    xbootldrMountPoint = "/boot";
    configurationLimit = 8;
  };
  boot.loader.efi = {
    efiSysMountPoint = "/efi";
    # The board has no EFI runtime services (efi=noruntime): bootctl must not touch NVRAM.
    canTouchEfiVariables = false;
  };

  networking.hostName = "book4";
  time.timeZone = "Europe/Amsterdam";
  i18n.defaultLocale = "en_US.UTF-8";

  # Desktop. Plasma on Wayland is what the community image ships and tests.
  services.desktopManager.plasma6.enable = true;
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  security.rtkit.enable = true;
  services.power-profiles-daemon.enable = true;
  services.fwupd.enable = false; # nothing to update from Linux on this board

  # Change the name, then set a password with `nixos-enter` + `passwd` after install.
  users.users.user = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
      "video"
    ];
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];

  environment.systemPackages = with pkgs; [
    git
    vim
    firefox
    vulkan-tools
    mesa-demos
  ];

  system.stateVersion = "26.05";
}
