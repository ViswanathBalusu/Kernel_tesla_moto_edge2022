GKI kernel **5.10.240-android12-9** with KernelSU and SUSFS for the **Motorola Edge 2022 (tesla)**,
firmware **V1STS35H.71-19-14** only. Built by [this run](@RUN_URL@).

| Build | Root | Manager app (must match) |
|---|---|---|
| `kernelsu` | KernelSU `@KERNELSU_COMMIT@` (version @KERNELSU_COUNT@) + SUSFS `@SUSFS_COMMIT_KERNELSU@` | [KernelSU 32730](https://github.com/WildKernels/GKI_KernelSU_SUSFS/releases/download/r23/KernelSU_v3.3.1-50-g64833c00_32730-release.apk) |
| `next` | KernelSU-Next `@NEXT_COMMIT@` (version @NEXT_COUNT@) + SUSFS `@SUSFS_COMMIT_NEXT@` | [KernelSU-Next 33767](https://github.com/KernelSU-Next/KernelSU-Next/actions/runs/50348807581/artifacts/17250907879) (normal) or [spoofed](https://github.com/KernelSU-Next/KernelSU-Next/actions/runs/50348807581/artifacts/17250322418); needs a GitHub login |

Use these manager versions, not the newest store release: app and kernel must have the same
interface version, otherwise the app reports one of them as too low.

The kernel reports the stock version text and stock `/proc/config.gz`. The real settings are
in the `-config` file of each build.

### Install

Back up your current `boot` first (PBRP > Backup).

- **AnyKernel3 zip** (PBRP > Install): only on a **stock** `boot`. It keeps the ramdisk on the
  phone, so a `boot` that KernelSU or Magisk already patched would end up with two root
  implementations.
- **boot.img with fastboot**: this release has no `boot.img`, because making one needs the
  stock `boot.img` from your firmware, which is not redistributed here. Build it with
  `scripts/pack_boot.py <firmware>/boot.img tesla-5.10.240-<build>-Image.gz boot-new.img --avbtool <avbtool>`
  and flash it to the current slot (`fastboot getvar current-slot`).

To undo, flash `boot.img` from the factory firmware to the same slot.

### Tested

- Kernel symbols match all 2463 used by the stock driver modules and Google's ABI list (7262).
- PBRP starts in QEMU with both builds (24 of 25 feature checks, same as the stock kernel).
- `next` runs on an Edge 2022: all drivers load, Wi-Fi, cameras, sensors and NFC are found,
  the manager works, Play Integrity reports BASIC (the bootloader is unlocked).
- `kernelsu` has not been started on a phone.
