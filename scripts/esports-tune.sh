#!/system/bin/sh
# Optional runtime competitive PUBG Mobile / BGMI esports tuning script for OnePlus 15R.
# Run as root (Termux `su -c sh esports-tune.sh` or KSU post-fs-data/service.sh).
# Safe: only adjusts runtime sysctls; does not persist across reboot unless placed in a KSU module.

set -eu

# 1. Networking: BBR + fq_codel, low-latency TCP/UDP socket tuning, zero bufferbloat
# Preserve OnePlus 15R stock high-watermark buffers (rmem_max=16 MiB, netdev_max_backlog=100000)
# and keep passive ECN (2) so mobile carrier NATs do not drop SYN packets.
sysctl -w net.ipv4.tcp_congestion_control=bbr >/dev/null 2>&1 || true
sysctl -w net.core.default_qdisc=fq_codel >/dev/null 2>&1 || true
sysctl -w net.ipv4.tcp_fastopen=3 >/dev/null 2>&1 || true
sysctl -w net.ipv4.tcp_ecn=2 >/dev/null 2>&1 || true
sysctl -w net.ipv4.tcp_slow_start_after_idle=0 >/dev/null 2>&1 || true
sysctl -w net.ipv4.tcp_no_metrics_save=1 >/dev/null 2>&1 || true
sysctl -w net.ipv4.tcp_notsent_lowat=16384 >/dev/null 2>&1 || true
sysctl -w net.core.rmem_max=16777216 >/dev/null 2>&1 || true
sysctl -w net.core.wmem_max=8388608 >/dev/null 2>&1 || true
sysctl -w net.ipv4.udp_rmem_min=16384 >/dev/null 2>&1 || true
sysctl -w net.ipv4.udp_wmem_min=16384 >/dev/null 2>&1 || true

# 2. Memory & frame-pacing hygiene (keep game textures/shaders warm, reduce background writeback spikes)
sysctl -w vm.vfs_cache_pressure=50 >/dev/null 2>&1 || true
sysctl -w vm.stat_interval=10 >/dev/null 2>&1 || true
sysctl -w vm.dirty_background_ratio=5 >/dev/null 2>&1 || true
sysctl -w vm.dirty_ratio=15 >/dev/null 2>&1 || true

# 3. Disable kernel printk console spam overhead
sysctl -w kernel.printk="1 4 1 7" >/dev/null 2>&1 || true
sysctl -w kernel.sched_schedstats=0 >/dev/null 2>&1 || true

echo "OP15R Esports runtime tuning applied:"
sysctl net.ipv4.tcp_congestion_control net.core.default_qdisc net.ipv4.tcp_slow_start_after_idle vm.vfs_cache_pressure
