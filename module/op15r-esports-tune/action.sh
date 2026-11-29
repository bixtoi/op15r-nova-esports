#!/system/bin/sh
# Triggered when tapping the Action button in SukiSU Nova / KernelSU / Magisk Manager.
MODDIR="${0%/*}"
sh "$MODDIR/tune.sh" | tee "$MODDIR/last-run.log"
