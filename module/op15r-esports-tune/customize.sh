#!/system/bin/sh
# OP15R Nova Esports Tune — zero-mount sysctl module (no system/ overlay).
SKIPUNZIP=0

ui_print " "
ui_print "*****************************************"
ui_print "  OP15R Nova Esports Tune (v1.0.0)"
ui_print "  Zero-mount sysctl module (KSU/Magisk)"
ui_print "*****************************************"
ui_print " "

MODEL="$(getprop ro.product.model 2>/dev/null || echo unknown)"
ui_print "- Device : $MODEL"
ui_print "- Kernel : $(uname -r 2>/dev/null || echo unknown)"
ui_print "- Mode   : service.sh + action.sh (zero filesystem mounts)"

set_perm "$MODPATH/tune.sh"    0 0 0755
set_perm "$MODPATH/service.sh" 0 0 0755
set_perm "$MODPATH/action.sh"  0 0 0755

ui_print "- Applying initial esports sysctls..."
sh "$MODPATH/tune.sh" --quiet || true
ui_print "- Done! Reboot or tap Action in Manager to verify."
