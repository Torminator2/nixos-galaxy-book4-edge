# NixOS on the Galaxy Book4 Edge 15.6" (NP750XQA, Snapdragon X Plus X1P42100)

This flake packages the community port at
[Nehal-aditya/book4-edge-linux](https://github.com/Nehal-aditya/book4-edge-linux) as NixOS.
That port is a fork of ciscobugger's work, and its author runs it as a daily machine on
this exact board. Your first attempt used the Vivobook S15 DTB, which is the wrong
board: that is why USB and most drivers were missing.

| Piece | Where |
|---|---|
| Kernel: `zensanp/linux-book4-edge` (Linux 7.2.0) + the port's 4 patches + its config | [pkgs/kernel.nix](pkgs/kernel.nix) |
| Board DTB `qcom/x1p42100-samsung-galaxy-book4-edge-np750xqa.dtb` (from patch 0003) | [modules/book4-edge.nix](modules/book4-edge.nix) |
| Samsung DSP/GPU firmware, Wi-Fi board file | [pkgs/default.nix](pkgs/default.nix), [pkgs/ath12k-board.nix](pkgs/ath12k-board.nix) |
| EC driver (battery, AC, temperatures, fan) | [pkgs/ec-driver.nix](pkgs/ec-driver.nix) |
| USB-C charging daemon | [pkgs/pd-charge.nix](pkgs/pd-charge.nix) |
| ALSA UCM profile, speaker channel map | [pkgs/ucm.nix](pkgs/ucm.nix) |
| Bootable USB system (ext4, no squashfs) | [hosts/usb.nix](hosts/usb.nix) |
| Installed system (dual boot, Plasma 6) | [hosts/book4/](hosts/book4/configuration.nix) |

What to expect, per the port: display, GPU, keyboard, touchpad (your unit has the
Zinitix `ZNT0001` pad, which the DTS targets), UFS, Wi-Fi, Bluetooth, speakers, mics,
battery and USB-C charging work. Suspend is unverified. HDMI, the SD card and the second
USB2 port are not wired up, and there is no RTC. The camera needs a patched libcamera,
which this flake does not include yet.

## Firmware

`firmware/qcom/x1p42100/SAMSUNG/NP750XQA/` holds the signed blobs copied from this
laptop's Windows driver store. They are newer than the community set, so the hashes
differ. Copying from the driver store also avoids the BitLocker problem you hit with
qcom-firmware-extract.

The flake uses the community-verified set by default. To use your own copy, set
`hardware.book4-edge.firmwareSource` (see [configuration.nix](hosts/book4/configuration.nix)).
These files carry no redistribution licence. `.gitignore` keeps them out of git, so never
push them to a public repository.

---

## Step 0: before touching the firmware settings

1. **Back up your BitLocker recovery key.** C: is encrypted. Turning off Secure Boot
   changes PCR7, and Windows will then ask for the key. In an *admin* PowerShell:
   ```powershell
   manage-bde -protectors -get C:
   ```
   Write down the 48-digit recovery password, or confirm that it appears at
   https://account.microsoft.com/devices/recoverykey.
2. **Suspend BitLocker** for the next few reboots so you are not asked for it:
   ```powershell
   Suspend-BitLocker -MountPoint C: -RebootCount 3
   ```

## Step 1: build the USB image

The image is about 2–3 GB, and the kernel build needs about 10 GB of scratch space.
This laptop has only 15 GB free on C:, so building it here is too tight.

**Option A, GitHub Actions (recommended).** Push this folder to a new public GitHub repo.
`firmware/` is ignored, so no blobs get uploaded. The workflow in
[.github/workflows/build.yml](.github/workflows/build.yml) builds natively on a free
arm64 runner, which takes about 1–2 hours, mostly the kernel. Download the
`nixos-book4-edge-usb` artifact. It also contains `flake.lock`: commit that file so
local rebuilds use the same nixpkgs.

**Option B, locally in WSL (Debian, aarch64).** First free at least 30 GB. Then:
```sh
sh <(curl -L https://nixos.org/nix/install) --no-daemon
echo 'experimental-features = nix-command flakes' >> ~/.config/nix/nix.conf
nix build .#usb-image-mbr -L  # result/nixos-book4-edge-usb-mbr.raw.zst
```

## Step 2: write it to a USB drive (8 GB or more; a USB SSD is nicer)

The artifact is `nixos-book4-edge-usb-mbr.raw.zst`. Decompress it with 7-Zip (zstd build),
or in WSL with `zstd -d`. Then write the `.raw` file with Rufus in DD mode, or with
balenaEtcher. This erases the USB drive.

**The image must use an MBR partition table.** This laptop's firmware does not list
GPT-partitioned removable drives in the F10 menu at all. The Ubuntu ISOs boot because
they are MBR. `nix build .#usb-image-mbr` converts the repart image with
[tools/gpt2mbr.py](tools/gpt2mbr.py). Confirmed booting from a microSD card in a USB-A
card reader.

## Step 3: firmware settings and first boot

1. Reboot and press **F2** at the Samsung logo to open BIOS setup. Set **Secure Boot**
   to **Off**: the kernel is unsigned.
2. Plug in the USB drive. Reboot, then press **F10** for the boot menu and pick the USB drive.
3. systemd-boot shows **NixOS USB (Galaxy Book4 Edge)**. It logs in as `nixos`
   automatically (password `nixos`).
4. Check the hardware:
   ```sh
   nmtui                                   # Wi-Fi
   cat /sys/class/power_supply/*/capacity  # battery (needs ADSP firmware + EC driver)
   dmesg | grep -iE 'remoteproc|adsp|cdsp|msm|ath12k'
   systemctl status book4-pd-charge
   ```
   If it hangs early, pick **NixOS USB (safe: no DSPs)** to tell whether the hang is a
   firmware load. Press `e` in the menu to edit the kernel command line.

The stick is a full, persistent NixOS. You can use it as is, and
`nixos-rebuild switch --flake /etc/book4-flake#usb` works from it (after copying the flake
somewhere writable).

## Step 4: install to the internal disk (dual boot)

**Free space first.** The 477 GB disk has only about 15 GB free. In Windows, clean up
until you have at least 60 GB free. Then open Disk Management → right-click C: → **Shrink
Volume**. Shrinking works on BitLocker volumes. Leave the space unallocated.

Then, on the USB system (the internal disk is `/dev/sda`, Windows' ESP is `/dev/sda1`):
```sh
sudo -i
lsblk -o NAME,SIZE,FSTYPE,UUID,LABEL /dev/sda           # check the layout first
sgdisk -n 0:0:+2G -t 0:ea00 -c 0:XBOOTLDR /dev/sda      # kernels/initrds (Windows ESP is too small)
sgdisk -n 0:0:0   -t 0:8300 -c 0:nixos    /dev/sda      # root: rest of the free space
partprobe /dev/sda; lsblk /dev/sda                      # note the two new partition numbers
mkfs.vfat -F32 -n XBOOTLDR /dev/sdaN                    # N = the 2G partition
mkfs.ext4 -L nixos /dev/sdaM                            # M = the big one
mount /dev/disk/by-label/nixos /mnt
mkdir -p /mnt/boot /mnt/efi
mount /dev/disk/by-label/XBOOTLDR /mnt/boot
mount /dev/sda1 /mnt/efi

mkdir -p /mnt/etc && cp -rL /etc/book4-flake /mnt/etc/nixos && chmod -R u+w /mnt/etc/nixos
blkid /dev/sda1        # put this UUID into /mnt/etc/nixos/hosts/book4/hardware-configuration.nix
vim /mnt/etc/nixos/hosts/book4/configuration.nix        # username, timezone
nixos-install --flake /mnt/etc/nixos#book4
nixos-enter --root /mnt -c 'passwd user'                # the username you chose
```
The kernel is already in the USB drive's store, so only the desktop gets downloaded.
systemd-boot goes into Windows' ESP, next to Windows Boot Manager, and adds Windows to
its own menu.

## Step 5: make the firmware boot it

The board has no EFI runtime services under Linux, so `bootctl`/`efibootmgr` cannot add a
boot entry. Add one from **Windows** instead, in an admin PowerShell:
```powershell
bcdedit /copy '{bootmgr}' /d "NixOS"
```
That prints a `{GUID}`. Use it in:
```powershell
bcdedit /set '{GUID}' path \EFI\systemd\systemd-bootaa64.efi
```
```powershell
bcdedit /set '{fwbootmgr}' displayorder '{GUID}' /addlast
```
Now F10 at boot offers "NixOS". Use `/addfirst` instead to make it the default; systemd-boot
can still start Windows.

**If the Samsung firmware ignores that entry**, the port's fallback is to put systemd-boot
at the path the firmware always starts. Copy the original Windows boot manager to
`\EFI\Microsoft\Boot\bootmgfw-orig.efi` and add a systemd-boot entry for it, then copy
`systemd-bootaa64.efi` over `bootmgfw.efi`. Windows updates sometimes restore the
original file, and BitLocker will ask for the key once. Use this only if the entry above
does not work.

## Step 6: after the first boot

- `cat /proc/asound/cards`. Put the long name in `hardware.book4-edge.audio.cardLongName`
  and run `sudo nixos-rebuild switch --flake /etc/nixos#book4`. Until then, speakers and
  mics have no UCM profile.
- Re-enable BitLocker protection in Windows (it resumes on its own after the reboot count).
- Set `hardware.book4-edge.bluetoothAddress` to the address Windows shows for the
  Bluetooth adapter. Until it is set, the controller stays unconfigured.

## Troubleshooting

- **Black screen after the kernel starts.** Try the safe entry. In the systemd-boot menu,
  press `e` and remove `quiet`, or add `loglevel=7`.
- **Battery stuck or not charging.** Run `journalctl -u book4-pd-charge`. Read the port's
  `reports/ec/07-pdic-s2mm006.md` before changing anything there: two PD-controller writes
  can cut power to the machine.
- **Wi-Fi "failed to fetch board data".** The board file did not win the collision. Check
  `ls -l /run/current-system/firmware/ath12k/WCN7850/hw2.0/`.
- **Clock wrong.** There is no RTC. timesyncd corrects the time once the network is up.
- **Get back to Windows.** Use F10 → Windows Boot Manager, or Windows in the systemd-boot menu.
