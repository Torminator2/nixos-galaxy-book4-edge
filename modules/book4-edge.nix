# Hardware support for the Samsung Galaxy Book4 Edge 15.6 (NP750XQA, X1P42100).
# Translates the community port (github.com/Nehal-aditya/book4-edge-linux) into NixOS.
{
  config,
  lib,
  pkgs,
  book4Src,
  ...
}:
let
  cfg = config.hardware.book4-edge;
  b4 = pkgs.book4-edge;

  fwDir = "qcom/x1p42100/SAMSUNG/NP750XQA";
  # Needed before the root filesystem: display/GPU (zap shader) and the DSPs
  # (the ADSP also runs battery, charger and USB-C state via pmic_glink).
  earlyFirmware = [
    "qcdxkmsucpurwa.mbn"
    "qcadsp8380.mbn"
    "adsp_dtbs.elf"
    "qccdsp8380.mbn"
    "cdsp_dtbs.elf"
  ];

  ucm = b4.ucm.override { inherit (cfg.audio) cardLongName; };
in
{
  options.hardware.book4-edge = {
    enable = lib.mkEnableOption "Samsung Galaxy Book4 Edge 15.6 (NP750XQA) support" // {
      default = true;
    };

    firmwareSource = lib.mkOption {
      type = lib.types.path;
      default = "${book4Src}/firmware/qcom/x1p42100/SAMSUNG/NP750XQA";
      defaultText = lib.literalExpression ''"''${book4}/firmware/qcom/x1p42100/SAMSUNG/NP750XQA"'';
      description = ''
        Directory with the Samsung-signed DSP/GPU firmware for this board. The default is
        the set the community port verified. Point it at your own copy from Windows
        (e.g. `./firmware/qcom/x1p42100/SAMSUNG/NP750XQA`) to use your newer versions.
      '';
    };

    charging.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Run the USB-C charging daemon (book4-pd-charge). Without it the battery only
        trickle-charges (~300 mA). It writes to the PD controller and charger over I2C.
      '';
    };

    bluetoothAddress = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "8C:B0:E9:12:34:56";
      description = ''
        Bluetooth public address to program at boot. Nothing injects one on this
        platform, so the controller stays unconfigured until it is set. Take it from
        Windows (Device Manager, Bluetooth adapter, Advanced).
      '';
    };

    audio.cardLongName = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        The sound card's long name (second line of `cat /proc/asound/cards`). ALSA
        selects the UCM profile by it, so speakers and mics only show up once it is set.
      '';
    };

    gpuMinFreq = lib.mkOption {
      type = lib.types.nullOr lib.types.int;
      default = 1107000000;
      description = ''
        Adreno devfreq floor in Hz. The GPU idles at 280 MHz and does not ramp for
        desktop animations; the port uses 1107 MHz. Set to null to leave it alone.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        hardware.deviceTree = {
          enable = true;
          name = "qcom/x1p42100-samsung-galaxy-book4-edge-np750xqa.dtb";
        };

        boot.kernelPackages = b4.kernelPackages;
        boot.extraModulePackages = [ config.boot.kernelPackages.samsung-galaxybook-ec ];
        boot.kernelModules = [
          "samsung-galaxybook-ec"
          "i2c-dev"
          "uinput"
          "uhid"
          "rfcomm" # before bluetoothd, or the Hands-Free profile cannot register
        ];

        boot.kernelParams = [
          "clk_ignore_unused"
          "pd_ignore_unused"
          # No EFI runtime services on this board.
          "efi=noruntime"
        ];

        # The port's initramfs list (boot/mkinitcpio-book4.conf), loaded early like there.
        boot.initrd.includeDefaultModules = false;
        boot.initrd.kernelModules = [
          "phy_qcom_qmp_ufs"
          "ufs_qcom"
          "i2c_qcom_geni"
          "i2c_hid_of"
          "i2c_hid_of_elan"
          "qcom_q6v5_pas"
          "qcom_pd_mapper"
          "pmic_glink"
          "pmic_glink_altmode"
          "qcom_battmgr"
          "dispcc_x1e80100"
          "gpucc_x1p42100"
          "panel_edp"
          "pwm_bl"
          "leds_qcom_lpg"
          "msm"
          "phy_snps_eusb2"
          "phy_nxp_ptn3222"
          "phy_qcom_qmp_combo"
          "phy_qcom_qmp_usb"
          "phy_qcom_qmp_pcie"
          "qcom_cpucp_mbox"
          "llcc_qcom"
          "icc_bwmon"
        ];
        boot.initrd.availableKernelModules = [
          "phy_qcom_eusb2_repeater"
          "usb_storage"
          "uas"
          "sd_mod"
          "dm_mod"
          "dm_crypt"
        ];

        hardware.enableRedistributableFirmware = true;
        hardware.firmware = [
          (b4.mkFirmware cfg.firmwareSource)
          (lib.hiPrio b4.ath12kBoard) # must win over linux-firmware's board-2.bin
        ];
        boot.initrd.extraFirmwarePaths = map (f: "${fwDir}/${f}") earlyFirmware;

        # TPM waits stall boot on these machines.
        systemd.tpm2.enable = false;
        boot.initrd.systemd.tpm2.enable = false;

        # No working RTC: the clock is wrong until NTP syncs.
        services.timesyncd.enable = lib.mkDefault true;

        hardware.graphics.enable = lib.mkDefault true;
        hardware.bluetooth.enable = lib.mkDefault true;

        # Wi-Fi: the port runs NetworkManager on iwd; wpa_supplicant was not tested.
        networking.networkmanager.enable = lib.mkDefault true;
        networking.networkmanager.wifi.backend = lib.mkDefault "iwd";
        networking.wireless.iwd.settings.General.EnableNetworkConfiguration = lib.mkDefault false;

        # Memory: the port's fix for desktop freezes is patch 0004 + MGLRU + zram.
        zramSwap = {
          enable = lib.mkDefault true;
          algorithm = lib.mkDefault "zstd";
          memoryPercent = lib.mkDefault 50;
        };
        boot.kernel.sysctl = {
          "vm.swappiness" = lib.mkDefault 180;
          "vm.watermark_boost_factor" = lib.mkDefault 0;
          "vm.watermark_scale_factor" = lib.mkDefault 125;
          "vm.page-cluster" = lib.mkDefault 0;
        };
        systemd.tmpfiles.rules = [
          "w- /sys/kernel/mm/lru_gen/enabled - - - - y"
          "w- /sys/kernel/mm/lru_gen/min_ttl_ms - - - - 1000"
        ];
        services.earlyoom.enable = lib.mkDefault true;

        # The I2C-HID keyboard is misread as a tablet pad, so libinput ignores it.
        # Must sort right after 60-input-id.rules, hence a rules package, not extraRules.
        services.udev.packages = [
          (pkgs.writeTextDir "lib/udev/rules.d/61-book4-keyboard-not-a-tablet.rules" (
            builtins.readFile "${book4Src}/userspace/udev/61-book4-keyboard-not-a-tablet.rules"
          ))
        ];

        environment.systemPackages = [
          pkgs.i2c-tools
          pkgs.dtc
          pkgs.pciutils
          pkgs.usbutils
        ];

        # Audio: UCM profile + 4-slot speaker channel map.
        environment.sessionVariables.ALSA_CONFIG_UCM2 = "${ucm}/share/alsa/ucm2";
        systemd.user.services.pipewire.environment.ALSA_CONFIG_UCM2 = "${ucm}/share/alsa/ucm2";
        systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = "${ucm}/share/alsa/ucm2";
        services.pipewire.wireplumber.configPackages = [
          (pkgs.writeTextDir "share/wireplumber/wireplumber.conf.d/51-book4-speaker-position.conf" (
            builtins.readFile "${book4Src}/userspace/audio/51-book4-speaker-position.conf"
          ))
        ];
      }

      (lib.mkIf (cfg.gpuMinFreq != null) {
        services.udev.extraRules = ''
          SUBSYSTEM=="devfreq", KERNEL=="3d00000.gpu", ATTR{min_freq}="${toString cfg.gpuMinFreq}"
        '';
      })

      (lib.mkIf cfg.charging.enable {
        systemd.services.book4-pd-charge = {
          description = "Book4 Edge USB-C charging (PDIC consumer switch, ISL9241 charger)";
          wantedBy = [ "multi-user.target" ];
          after = [ "systemd-modules-load.service" ];
          serviceConfig = {
            ExecStart = lib.getExe b4.pdCharge;
            Restart = "always";
            RestartSec = 5;
          };
        };
      })

      (lib.mkIf (cfg.bluetoothAddress != null) {
        systemd.services.book4-bt-address = {
          description = "Set the Bluetooth public address";
          wantedBy = [ "bluetooth.target" ];
          before = [ "bluetooth.target" ];
          after = [ "bluetooth.service" ];
          requires = [ "bluetooth.service" ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
          };
          script = ''
            for i in $(seq 1 20); do
              [ -e /sys/class/bluetooth/hci0 ] && break
              sleep 0.5
            done
            ${pkgs.bluez}/bin/btmgmt --index 0 public-addr ${cfg.bluetoothAddress}
          '';
        };
      })
    ]
  );
}
