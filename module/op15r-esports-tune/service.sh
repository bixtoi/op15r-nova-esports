#!/system/bin/sh
# Runs on every boot in late_start service mode (KSU / SukiSU Nova / Magisk / APatch).
MODDIR="${0%/*}"

# Pass 1: apply early before late network services spin up
sh "$MODDIR/tune.sh" --quiet

# Wait for Android boot completion (and vendor post_boot scripts) up to 90s
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ] && [ "$i" -lt 45 ]; do
  sleep 2
  i=$((i + 1))
done
sleep 5

# Pass 2: reapply after init.qcom.post_boot.sh so vendor defaults do not override our sysctls
sh "$MODDIR/tune.sh" > "$MODDIR/last-run.log" 2>&1
