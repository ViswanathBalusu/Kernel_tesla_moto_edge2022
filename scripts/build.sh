#!/bin/bash
# Build the GKI kernel of the Motorola Edge 2022 (tesla) with KernelSU and SUSFS.
#
#   scripts/build.sh fetch      download the pinned sources and toolchain
#   scripts/build.sh prepare    reset the kernel tree and add KernelSU and SUSFS
#   scripts/build.sh kernel     compile
#   scripts/build.sh check      compare the kernel interface with stock
#   scripts/build.sh package    write the AnyKernel3 zip to out/
#   scripts/build.sh all        everything above
#
# Settings (environment):
#   ROOT=kernelsu|next|none   root implementation (default kernelsu)
#   WORK=<folder>             sources and build files, about 20 GB (default ./work);
#                             must be on a Linux file system
#   JOBS=<n>                  parallel compile jobs (default: all CPUs)
#   BOOT_IMG=<file>           stock boot.img; if set, package also writes a flashable boot.img
set -euo pipefail

TOP="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(readlink -m "${WORK:-$TOP/work}")"
ROOT="${ROOT:-kernelsu}"
JOBS="${JOBS:-$(nproc)}"
SRC="$WORK/src"; EXT="$WORK/ext"; OUT="$WORK/out-$ROOT"; KERNEL="$SRC/common"
DIST="$TOP/out/$ROOT"
WILD="$EXT/wild/.github"
. "$TOP/versions.env"
# The exact version of the stock kernel, so that apps see the stock text.
STOCK_VERSION=5.10.240-android12-9-00006-g25161a557b20-ab14744618

case "$ROOT" in
    kernelsu) KSU_DIR=KernelSU; KSU_COUNT=$KERNELSU_COUNT; KSU_TAG=$KERNELSU_TAG; SUSFS_COMMIT=$SUSFS_COMMIT_KERNELSU ;;
    next) KSU_DIR=KernelSU-Next; KSU_COUNT=$NEXT_COUNT; KSU_TAG=$NEXT_TAG; SUSFS_COMMIT=$SUSFS_COMMIT_NEXT ;;
    none) ;;
    *) echo "ROOT must be kernelsu, next or none" >&2; exit 1 ;;
esac

die() { echo "ERROR: $*" >&2; exit 1; }
retry() { local n; for n in 1 2 3 4; do "$@" && return; echo "retry $n: $*" >&2; sleep $((n * 10)); done; "$@"; }

# checkout <folder> <url> <commit>: only that commit, no history
checkout() {
    local d="$EXT/$1"
    [ -d "$d/.git" ] || git init -q "$d"
    git -C "$d" cat-file -e "$3^{commit}" 2>/dev/null || retry git -C "$d" fetch -q --depth 1 "$2" "$3"
    git -C "$d" checkout -q -f --detach "$3"
    git -C "$d" clean -qfdx
}

fetch() {
    mkdir -p "$SRC" "$EXT"
    cd "$SRC"
    [ -d .repo/manifests ] || retry repo init -q -u https://android.googlesource.com/kernel/manifest -b common-android12-5.10-2025-09 --depth=1 </dev/null
    cp "$TOP/manifest/tesla.xml" .repo/manifests/tesla.xml
    repo init -q -m tesla.xml </dev/null
    retry repo sync -c --no-tags --no-clone-bundle --force-sync -j8
    checkout wild "$WILD_REPO" "$WILD_COMMIT"
    checkout AnyKernel3 "$ANYKERNEL_REPO" "$ANYKERNEL_COMMIT"
    case "$ROOT" in
        kernelsu) checkout KernelSU "$KERNELSU_REPO" "$KERNELSU_COMMIT" ;;
        next) checkout KernelSU-Next "$NEXT_REPO" "$NEXT_COMMIT" ;;
    esac
    [ "$ROOT" = none ] || checkout susfs4ksu "$SUSFS_REPO" "$SUSFS_COMMIT"
}

add_fragment() { python3 "$WILD/scripts/append_fragment.py" "$1" --dest "$KERNEL/wild_defconfig.fragment" --label "$(basename "$1")"; }

add_root() {
    cp -a "$EXT/$KSU_DIR" "$SRC/$KSU_DIR"
    local kbuild="$SRC/$KSU_DIR/kernel/Kbuild"
    # The version normally comes from counting the git history, which is not downloaded.
    sed -i -e '/fetch --unshallow/d' -e "s/^KSU_GIT_VERSION := .*/KSU_GIT_VERSION := $KSU_COUNT/" \
           -e "s/^KSU_GIT_TAG := .*/KSU_GIT_TAG := $KSU_TAG/" "$kbuild"
    grep -q "^KSU_GIT_VERSION := $KSU_COUNT$" "$kbuild" || die "cannot set the KernelSU version"
    # build.sh cleans the tree before there is a .config, where this check would stop it.
    sed -i 's/$(error "KernelSU requires either CONFIG_KPROBES/$(warning "KernelSU requires either CONFIG_KPROBES/' "$kbuild"

    ln -s "../../$KSU_DIR/kernel" "$KERNEL/drivers/kernelsu"
    printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "$KERNEL/drivers/Makefile"
    sed -i '/endmenu/i source "drivers/kernelsu/Kconfig"' "$KERNEL/drivers/Kconfig"
    grep -q kernelsu "$KERNEL/drivers/Kconfig" || die "drivers/Kconfig was not changed"
    add_fragment "$WILD/actions/root-setup/enable-root-configuration.fragment"
}

# The same steps, with the same scripts, as WildKernels' susfs, susfs-config and
# susfs-patches actions for android12-5.10.
add_susfs() {
    local s="$EXT/susfs4ksu/kernel_patches" p=50_add_susfs_in_gki-android12-5.10.patch
    if [ "$ROOT" = kernelsu ]; then   # KernelSU-Next already contains this part
        local own="$WILD/patches/susfs-ksu/10_enable_susfs_for_ksu.patch"
        ( cd "$SRC/$KSU_DIR"; patch -p1 --dry-run -f < "$own" >/dev/null || own="$s/KernelSU/10_enable_susfs_for_ksu.patch"; patch -p1 -f < "$own" )
    fi
    add_fragment "$WILD/actions/susfs-config/enable-susfs-kernel-configs.fragment"
    cd "$KERNEL"
    cp "$s"/fs/* fs/
    cp "$s"/include/linux/* include/linux/
    python3 "$WILD/scripts/susfs_guard_priority_helpers.py" fs/susfs.c
    grep -q i_user_ns include/linux/fs.h || python3 "$WILD/scripts/susfs_idmap_compat.py" fs/susfs.c
    python3 "$WILD/scripts/susfs_restore_context.py" "$s/$p" .
    patch -p1 -f < "$s/$p"
    python3 "$WILD/scripts/susfs_fdinfo_fanotify_arity.py" .
    if grep -q 'VMA_PAD_START(' fs/proc/task_mmu.c && ! grep -qE '#include <linux/pgsize_migration(_inline)?\.h>|define VMA_PAD_START' fs/proc/task_mmu.c; then
        sed -i '1a #ifndef VMA_PAD_START\n#define VMA_PAD_START(vma) ((vma)->vm_end)\n#endif' fs/proc/task_mmu.c
    fi
}

prepare() {
    # These two folders are working copies; the originals are in .repo and ext/.
    git -C "$KERNEL" reset -q --hard
    git -C "$KERNEL" clean -qfdx
    rm -rf "$SRC/KernelSU" "$SRC/KernelSU-Next"

    add_fragment "$TOP/configs/tesla.fragment"
    if [ "$ROOT" != none ]; then add_root; add_susfs; fi

    sed -i '$d' "$KERNEL/scripts/setlocalversion"
    echo "echo \"${STOCK_VERSION#5.10.240}\"" >> "$KERNEL/scripts/setlocalversion"

    # /proc/config.gz shows the stock settings instead of the real ones, which would
    # list KernelSU and SUSFS (same method as WildKernels' stock-config action).
    cp "$TOP/data/stock_config" "$KERNEL/arch/arm64/configs/stock_defconfig"
    sed -i 's|$(obj)/config_data: $(KCONFIG_CONFIG) FORCE|$(obj)/config_data: arch/arm64/configs/stock_defconfig FORCE|' "$KERNEL/kernel/Makefile"
    grep -q 'config_data: arch/arm64/configs/stock_defconfig FORCE' "$KERNEL/kernel/Makefile" || die "kernel/Makefile was not changed"

    local rej; rej="$(find "$KERNEL" "$SRC"/KernelSU* -name '*.rej' 2>/dev/null || true)"
    [ -z "$rej" ] || die "patches did not apply: $rej"
}

kernel() {
    cd "$SRC"
    # Sourced by build/build.sh; merges the options collected above into .config.
    # OUT_DIR is still the folder given below here; build.sh compiles in its common/.
    cat > tesla.build.config <<'EOF'
POST_DEFCONFIG_CMDS="( cd ${KERNEL_DIR} && scripts/kconfig/merge_config.sh -m -O ${OUT_DIR}/common ${OUT_DIR}/common/.config ${ROOT_DIR}/common/wild_defconfig.fragment && make O=${OUT_DIR}/common ARCH=arm64 LLVM=1 olddefconfig )"
EOF
    BUILD_CONFIG_FRAGMENTS=tesla.build.config BUILD_CONFIG=common/build.config.gki.aarch64 \
    BUILD_GKI_ARTIFACTS="" BUILD_GKI_CERTIFICATION_TOOLS=0 BUILD_SYSTEM_DLKM=0 \
    SKIP_VENDOR_BOOT=1 SKIP_EXT_MODULES=1 SKIP_CP_KERNEL_HDR=1 \
    LTO=thin OUT_DIR="$OUT" DIST_DIR="$OUT/dist" build/build.sh -j"$JOBS"
    python3 "$WILD/scripts/verify_fragment.py" common/wild_defconfig.fragment --config "$OUT/common/.config"
}

check() {
    python3 "$TOP/scripts/check_abi.py" "$OUT/common/Module.symvers" --stock-abi "$KERNEL/android/abi_gki_aarch64.xml" \
        --modules "$TOP/data/stock_module_symbols.txt"
    grep -a -m1 -oF "Linux version $STOCK_VERSION " "$OUT/dist/Image" || die "unexpected kernel version"
    sh "$KERNEL/scripts/extract-ikconfig" "$OUT/dist/Image" | cmp - "$TOP/data/stock_config" || die "/proc/config.gz would not show the stock settings"
    echo "OK: version and /proc/config.gz are the same as in the stock kernel"
    if [ "$ROOT" != none ]; then grep -aq susfs "$OUT/dist/Image" || die "SUSFS is missing from the kernel"; fi
}

package() {
    local ak="$WORK/anykernel-$ROOT" name="tesla-5.10.240-$ROOT"
    rm -rf "$ak" "$DIST"; mkdir -p "$DIST"
    cp -a "$EXT/AnyKernel3" "$ak"; rm -rf "$ak/.git" "$ak/.github"
    cp "$TOP/anykernel/anykernel.sh" "$ak/anykernel.sh"
    cp "$OUT/dist/Image" "$ak/Image"
    ( cd "$ak" && zip -qr9 "$DIST/$name-AnyKernel3.zip" . )
    cp "$OUT/common/.config" "$DIST/config"
    cp "$TOP/versions.env" "$DIST/versions.env"
    gzip -9nc "$OUT/dist/Image" > "$DIST/Image.gz"
    if [ -n "${BOOT_IMG:-}" ]; then
        python3 "$TOP/scripts/pack_boot.py" "$BOOT_IMG" "$DIST/Image.gz" "$DIST/$name-boot.img" \
            --avbtool "$SRC/prebuilts/kernel-build-tools/linux-x86/bin/avbtool"
    fi
    ( cd "$DIST" && sha256sum -- * > SHA256SUMS && cat SHA256SUMS )
}

case "${1:-}" in
    fetch|prepare|kernel|check|package) "$1" ;;
    all) fetch; prepare; kernel; check; package ;;
    *) sed -n '2,20p' "$0"; exit 1 ;;
esac
