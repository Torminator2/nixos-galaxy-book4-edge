{
  description = "NixOS on the Samsung Galaxy Book4 Edge 15.6 (NP750XQA, Snapdragon X Plus X1P42100)";

  inputs = {
    # nixos-unstable as of 2026-12-01, pinned so the kernel build stays cached between
    # CI runs. Bump on purpose (it triggers a ~1.5 h kernel rebuild).
    nixpkgs.url = "github:NixOS/nixpkgs/c555305170f8bdcc9d420912c04cdf3d6d61d08c";

    # Community port for exactly this board: DTS, kernel patches, kernel config,
    # EC driver, charging daemon, ALSA UCM profile, firmware.
    # Pinned: bump deliberately, it is the thing most likely to change under you.
    book4 = {
      url = "github:Nehal-aditya/book4-edge-linux/d882a713dfdf07a2e3e59dd1d342ef721882446e";
      flake = false;
    };

    # Kernel tree the port is built and verified on (Linux 7.2, X1E/X1P laptop patches).
    linux-src = {
      url = "github:zensanp/linux-book4-edge/2685c75587ffb6478293f10ebcff46c7272cc721";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      book4,
      linux-src,
    }:
    let
      system = "aarch64-linux";
      lib = nixpkgs.lib;

      mkSystem =
        modules:
        lib.nixosSystem {
          inherit system;
          specialArgs = { flakeSelf = self; };
          modules = [ self.nixosModules.book4-edge ] ++ modules;
        };

      pkgs = import nixpkgs {
        inherit system;
        overlays = [ self.overlays.default ];
      };
    in
    {
      overlays.default = final: prev: {
        book4-edge = final.callPackage ./pkgs { inherit book4 linux-src; };
      };

      nixosModules.book4-edge = {
        imports = [ ./modules/book4-edge.nix ];
        nixpkgs.overlays = [ self.overlays.default ];
        _module.args.book4Src = book4;
      };

      # Bootable USB system (no squashfs, plain ext4 root): boot it, check the hardware,
      # then install to the internal disk from it.
      nixosConfigurations.usb = mkSystem [ ./hosts/usb.nix ];

      # The installed system. Edit hosts/book4/*.nix before installing.
      nixosConfigurations.book4 = mkSystem [ ./hosts/book4/configuration.nix ];

      packages.${system} = {
        # GPT image as systemd-repart builds it. The Book4 Edge firmware does NOT list
        # GPT-partitioned removable drives in its boot menu; use usb-image-mbr.
        usb-image = self.nixosConfigurations.usb.config.system.build.image;

        # Same image with an MBR partition table (EFI 0xEF + Linux 0x83), the layout the
        # firmware accepts (like the Ubuntu ISOs). NixOS mounts by label, so it boots as is.
        usb-image-mbr =
          pkgs.runCommand "nixos-book4-edge-usb-mbr"
            {
              nativeBuildInputs = [
                pkgs.zstd
                pkgs.python3
              ];
            }
            ''
              mkdir -p $out
              zstd -d ${self.packages.${system}.usb-image}/*.raw.zst -o gpt.raw
              python3 ${./tools/gpt2mbr.py} gpt.raw mbr.raw
              rm gpt.raw
              python3 ${./tools/disklayout.py} mbr.raw
              zstd -T0 --rm mbr.raw -o $out/nixos-book4-edge-usb-mbr.raw.zst
            '';
        kernel = pkgs.book4-edge.kernel;
        kernel-config = pkgs.book4-edge.kernelConfig;
        firmware = pkgs.book4-edge.firmware;
        ath12k-board = pkgs.book4-edge.ath12kBoard;
        default = self.packages.${system}.usb-image-mbr;
      };
    };
}
