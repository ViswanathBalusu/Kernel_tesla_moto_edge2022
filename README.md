# Kernel for the Motorola Edge 2022 (tesla)

Google's GKI kernel 5.10.240-android12-9 with KernelSU and SUSFS, built the way
[WildKernels](https://github.com/WildKernels/GKI_KernelSU_SUSFS) builds theirs.
For firmware **V1STS35H.71-19-14** only.

| Build | Root | Manager app |
|---|---|---|
| `kernelsu` | official KernelSU 3.3.1 + 50 commits | [KernelSU 32730](https://github.com/WildKernels/GKI_KernelSU_SUSFS/releases/download/r23/KernelSU_v3.3.1-50-g64833c00_32730-release.apk) |
| `next` | KernelSU-Next 3.4.2 + 427 commits | [KernelSU-Next 33767](https://github.com/KernelSU-Next/KernelSU-Next/actions/runs/50348807581/artifacts/17250907879) (zip, needs a GitHub login, available until 2027-03-18) |

Use these app versions, not the newest release. App and kernel must have the same
interface number (`KERNEL_SU_UAPI_VERSION` in `uapi/supercall.h`), otherwise the
app reports that one of them is too low and root does not work. The kernels here
have 6 (`kernelsu`) and 7 (`next`); the releases KernelSU 3.3.2 and KernelSU-Next
3.4.2 have 7 and 5. After changing a commit in `versions.env`, update these links.

Both include SUSFS. `ROOT=none` builds the same kernel without root, to find out
whether a problem comes from KernelSU.

## Why Google's source and not Motorola's

The kernel in this phone's `boot` partition is Google's own build, number
14744618 of `kernel/common` commit `25161a557b20`. Motorola's and MediaTek's
drivers are separate modules in `vendor_boot` and `vendor`; they stay stock.

[kernel-mtk](https://github.com/MotorolaMobilityLLC/kernel-mtk) and
[motorola-kernel-modules](https://github.com/MotorolaMobilityLLC/motorola-kernel-modules)
hold the source of those modules. They are only needed to change a driver, and
their tag for this phone (`MMI-V1STS35H.71-19-7`) is the older 5.10.233.

## Install

The bootloader must be unlocked and the firmware must be V1STS35H.71-19-14
(`adb shell uname -r` starts with `5.10.240-android12-9`). Only `boot` changes;
data and drivers stay as they are.

1. Keep a copy of the current `boot`, for example with PBRP's Backup.
2. Flash the `boot.img` to the current slot:

   ```
   adb reboot bootloader
   fastboot getvar current-slot
   fastboot flash boot_a tesla-5.10.240-kernelsu-boot.img     (or boot_b)
   fastboot reboot
   ```
3. Install the manager app that belongs to the build.

To undo, flash `boot.img` from the factory firmware to the same slot. If the
phone hangs, hold power + volume down to reach the bootloader.

The AnyKernel3 zip can be installed from PBRP instead. It keeps the ramdisk that
is on the phone, so use it only if `boot` is stock: a `boot` that was already
patched by KernelSU or Magisk would then contain two root implementations.

## Build on GitHub

Actions > Build kernel > Run workflow. Each run leaves one artifact per root
implementation.

## Releases

Push a tag that starts with `r` (for example `r1`) and `.github/workflows/release.yml`
builds both kernels and publishes a release with, for each build, the AnyKernel3 zip
(flash from PBRP), the `Image.gz` and the `config`. A `boot.img` for fastboot is added
to the release by hand, because building one needs the stock `boot.img` from the
firmware, which is not kept in this repository.

## Build on a PC

Linux with about 20 GB free, plus `git`, `python3`, `zip`, `rsync` and
[repo](https://gerrit.googlesource.com/git-repo).

```bash
ROOT=next WORK=~/kernel BOOT_IMG=<firmware>/boot.img scripts/build.sh all
```

With `BOOT_IMG` the result also contains a `boot.img` for fastboot. GitHub does
not build that file, because it needs the ramdisk from Motorola's firmware. To
make it from a GitHub artifact:

```bash
python3 scripts/pack_boot.py <firmware>/boot.img Image.gz boot-new.img --avbtool <avbtool>
```

## What is checked

The phone refuses a driver when a kernel symbol it uses has changed. `build.sh
check` fails unless

- all 2463 kernel symbols that the 407 stock modules use have the checksum those
  modules expect (`data/stock_module_symbols.txt`; one is optional and absent in
  stock too), and
- every symbol in Google's ABI list is unchanged.

## Hiding

The kernel reports the same version text and the same `/proc/config.gz` as the stock
kernel; `scripts/build.sh check` fails if they differ. The real settings are in the
`config` file of each build. To see on the phone which kernel runs, look at the
KernelSU version in the manager app. SUSFS does nothing beyond its defaults until
its [module](https://github.com/sidex15/susfs4ksu-module) is installed.

This does not change what Google's Play Integrity learns from the unlocked bootloader.

## Test status

2026-12-19. The phone runs a `next` build made on a PC. The `kernelsu` and `next` builds
from GitHub pass the symbol checks and the PBRP test below, but were not started on the phone.
The later version with the stock version text passes the same tests in QEMU.

| Test | Result |
|---|---|
| Android starts on the phone | yes |
| Stock modules loaded on the phone | 372 of 386; the rest are MediaTek profiling tools, USB network adapters and `zram`, which `moto_swap` replaces |
| Found by Android on the phone | Wi-Fi (connected), 6 cameras, 37 sensors, speaker output, NFC, charging |
| KernelSU-Next manager 33767 | works (reported by the owner) |
| Symbols used by the stock modules | all match |
| Google's ABI list, 7262 symbols | all match |
| PBRP in QEMU, 25 feature checks | 24 pass, same as the stock kernel; the last one needs the phone's TEE |
| Android in QEMU with stock `vendor_boot` | gets as far as the stock kernel: it needs the TEE to encrypt `/data` |
| KernelSU and SUSFS start | yes; granting root and hiding were not tried |

QEMU does not have the phone's hardware. Display, modem, camera, Wi-Fi, sleep and
battery use can only be tested on the phone. Not tested yet: calls and mobile data,
taking photos, sound, fingerprint, sleep, battery use, SUSFS hiding.

## Files

| | |
|---|---|
| `manifest/tesla.xml` | kernel source and compiler, as in Google's manifest for build 14744618 |
| `versions.env` | KernelSU, SUSFS, AnyKernel3 and WildKernels versions |
| `configs/tesla.fragment` | kernel options besides those of KernelSU and SUSFS |
| `scripts/build.sh` | the whole build; GitHub runs the same script |
| `data/stock_config` | settings of the stock kernel, shown in `/proc/config.gz` |
| `scripts/pack_boot.py` | puts a kernel into the stock `boot.img` |
| `anykernel/anykernel.sh` | installer; stops on other phones and other kernel versions |

## After a firmware update

1. Read the version in the new `boot.img`:
   `gzip -dc kernel | strings | grep 'Linux version'` (`kernel` comes from `unpack_bootimg.py`).
2. Copy the revisions of that build from
   `https://ci.android.com/builds/submitted/<number after ab>/kernel_aarch64/latest/raw/manifest_<number>.xml`
   into `manifest/tesla.xml`.
3. Take the `.ko` files out of the new `vendor_boot` and `vendor`, and run
   `scripts/list_module_symbols.py <folder> > data/stock_module_symbols.txt`.
4. Change the version in `scripts/build.sh` and `anykernel/anykernel.sh`.
