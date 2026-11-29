#!/system/bin/sh
# Shared tuning payload for OP15R Nova Esports Tune (service.sh + action.sh).
# Strictly preserves OnePlus 15R stock high-watermark buffers (rmem_max=16MiB,
# netdev_max_backlog=100000) and carrier-safe passive ECN (tcp_ecn=2).

QUIET=0
[ "${1:-}" = "--quiet" ] && QUIET=1

apply_sysctl() {
  key="$1"
  val="$2"
  sysctl -w "${key}=${val}" >/dev/null 2>&1 || true
}

# 1. Networking: BBR + fq_codel, low-latency TCP/UDP socket headroom, zero bufferbloat
apply_sysctl net.ipv4.tcp_congestion_control bbr
apply_sysctl net.core.default_qdisc fq_codel
apply_sysctl net.ipv4.tcp_fastopen 3
apply_sysctl net.ipv4.tcp_ecn 2
apply_sysctl net.ipv4.tcp_slow_start_after_idle 0
apply_sysctl net.ipv4.tcp_no_metrics_save 1
apply_sysctl net.ipv4.tcp_notsent_lowat 16384
apply_sysctl net.core.rmem_max 16777216
apply_sysctl net.core.wmem_max 8388608
apply_sysctl net.ipv4.udp_rmem_min 16384
apply_sysctl net.ipv4.udp_wmem_min 16384

# 2. Memory & frame-pacing hygiene (keep shaders/textures warm, fewer VM timer wakeups)
apply_sysctl vm.vfs_cache_pressure 50
apply_sysctl vm.stat_interval 10
apply_sysctl vm.dirty_background_ratio 5
apply_sysctl vm.dirty_ratio 15

# 3. Reduce kernel logging & scheduler stats accounting overhead
apply_sysctl kernel.printk "1 4 1 7"
apply_sysctl kernel.sched_schedstats 0

if [ "$QUIET" = 0 ]; then
  echo "=== OP15R Nova Esports Tune Active ==="
  sysctl \
    net.ipv4.tcp_congestion_control \
    net.core.default_qdisc \
    net.ipv4.tcp_fastopen \
    net.ipv4.tcp_ecn \
    net.ipv4.tcp_slow_start_after_idle \
    net.ipv4.tcp_no_metrics_save \
    net.ipv4.tcp_notsent_lowat \
    net.core.rmem_max \
    net.core.wmem_max \
    net.core.netdev_max_backlog \
    net.ipv4.udp_rmem_min \
    net.ipv4.udp_wmem_min \
    vm.vfs_cache_pressure \
    vm.stat_interval \
    vm.dirty_background_ratio \
    vm.dirty_ratio \
    kernel.sched_schedstats 2>/dev/null || true
fi
