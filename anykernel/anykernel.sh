### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

properties() { '
kernel.string=Motorola Edge 2022 (tesla) GKI 5.10.240 with KernelSU and SUSFS
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
do.check_boot_version=0
device.name1=tesla
device.name2=
device.name3=
device.name4=
device.name5=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
keycheck.timeout=10
'; } # end properties

block=boot
is_slot_device=auto
ramdisk_compression=auto
patch_vbmeta_flag=auto
no_magisk_check=1

. tools/ak3-core.sh

# The stock modules of other firmware versions may need a different kernel.
case "$(uname -r)" in
    5.10.240-android12-9-*) ;;
    *) ui_print "  -> Running kernel: $(uname -r)"
       ui_print "  -> This zip is for firmware with kernel 5.10.240-android12-9."
       abort "  -> Abort." ;;
esac

split_boot
if [ -f "$SPLITIMG/ramdisk.cpio" ]; then
    unpack_ramdisk
    write_boot
else
    flash_boot
fi
