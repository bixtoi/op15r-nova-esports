### AnyKernel3 Ramdisk Mod Script
## op15r-nova-esports - OnePlus 15R (CPH2767), GKI boot image (header v4, ramdisk in init_boot)

properties() { '
kernel.string=OP15R Nova Esports Kernel (Linux 6.12.69, GKI android16, Full-LTO)
do.devicecheck=0
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

. tools/ak3-core.sh;

ui_print " ";
ui_print "OP15R Nova Esports Kernel (OnePlus 15R / CPH2767)";
ui_print "Linux 6.12.69 | Full Clang LTO | BBR + fq_codel";
ui_print "SukiSU Nova + KPM + SUSFS + NoMount + BBG + NTSync";
ui_print "Manager: SukiSU Nova only (com.sukisu.nova)";
ui_print " ";

# Kernel lives in boot; ramdisk lives in init_boot and is left untouched.
split_boot;
flash_boot;
