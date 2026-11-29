#!/usr/bin/env bash
# Apply every source-level change to $KROOT/common.
# Strict: every pin is SHA-verified, every anchor is asserted, and any reject is fatal.
#
#   KROOT  workspace holding the repo-synced kernel tree ($KROOT/common is kernel/common)
#   WORK   scratch directory for the pinned upstream clones
#
# Order matters: SUSFS first (modifies fs/ and include/linux/), then ADB/JDWP socket hide,
# NoMount, Baseband Guard, NTSync, Unicode/IPv6 stealth, Full-LTO + C ashmem, and audited esports tuning.
set -euo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
source "$HERE/pins.env"
source "$HERE/scripts/lib.sh"
: "${KROOT:?}" "${WORK:?}"
K="$KROOT/common"
[ -d "$K/fs" ] || die "no kernel tree at $K"
mkdir -p "$WORK"
cd "$K"

# --------------------------------------------------------------------------------------------------------
say "1/11 fetch pinned upstreams"
clone_at "$NOVA_REPO"          "$KROOT/KernelSU"        "$NOVA_PIN"
clone_at "$SUSFS_REPO"         "$WORK/susfs4ksu"        "$SUSFS_PIN"
clone_at "$WILD_PATCHES_REPO"  "$WORK/wild-patches"     "$WILD_PATCHES_PIN"
clone_at "$WILD_GKI_REPO"      "$WORK/wild-gki"         "$WILD_GKI_PIN"
WILD_SCRIPTS="$WORK/wild-gki/.github/scripts"
WP="$WORK/wild-patches/common"

# --------------------------------------------------------------------------------------------------------
say "2/11 SukiSU Nova (Forgejo builtin unity @ ${NOVA_PIN:0:8}) — Nova signing key only"
NOVA="$KROOT/KernelSU"
[ -d "$NOVA/kernel/kbuild-config" ] || die "Nova checkout missing kernel/kbuild-config/"
short=$(git -C "$NOVA" rev-parse --short=8 HEAD)
KSU_VER="${MANAGER_VERSION_CODE:-35115}"
TAG="${MANAGER_VERSION_NAME:-v3.0.0-r1}"
echo "Nova kernel version: $KSU_VER ($TAG-$short@builtin)"

# Pin version.mk hermetically (Kleaf sandbox has no network) and strip -g0 in cflags.mk for gendwarfksyms
python3 - "$NOVA/kernel/kbuild-config/version.mk" "$NOVA/kernel/kbuild-config/cflags.mk" "$KSU_VER" "$TAG-$short@builtin" <<'PY'
import re, sys
ver_mk, cflags_mk, ver, full = sys.argv[1:5]

s = open(ver_mk, encoding="utf-8").read()
# Neutralize network/unshallow shell probes inside Kleaf sandbox
s = re.sub(r'^\$\(shell .*fetch --unshallow.*\)$', '# unshallow disabled for hermetic Kleaf build', s, flags=re.M)
s = re.sub(r'^KSU_RELEASE_VER\s*:=.*$', f'KSU_RELEASE_VER  := {full}', s, count=1, flags=re.M)
s = re.sub(r'^RELEASE_COMMITS\s*:=.*$', 'RELEASE_COMMITS  :=', s, count=1, flags=re.M)
s, n1 = re.subn(r'^KSU_VERSION\s*:=.*$', f'KSU_VERSION     := {ver}', s, count=1, flags=re.M)
s, n2 = re.subn(r'^KSU_VERSION_FULL\s*:=.*$', f'KSU_VERSION_FULL := {full}', s, count=1, flags=re.M)
if (n1, n2) != (1, 1):
    sys.exit(f"version.mk anchors moved: version={n1} full={n2}")
open(ver_mk, "w", encoding="utf-8").write(s)

c = open(cflags_mk, encoding="utf-8").read()
# core/init.o is built with -g0 upstream, which Android kABI tooling (gendwarfksyms) rejects for exported symbols
c, n3 = re.subn(r'^(CFLAGS_core/init\.o \+= )-g0 ', r'\1', c, count=1, flags=re.M)
if n3 != 1:
    sys.exit(f"cflags.mk -g0 anchor moved: matches={n3}")
open(cflags_mk, "w", encoding="utf-8").write(c)
print(f"version.mk pinned ({ver} / {full}); cflags.mk -g0 removed")
PY
grep -E '^KSU_PACKAGE_NAME|^KSU_EXPECTED_(SIZE|HASH)' "$NOVA/kernel/kbuild-config/manager.mk"

# Security hardening: strip the 4 extra foreign signing keys (including public dummy.keystore)
# so only the official SukiSU Nova manager signing key is trusted by default.
python3 - "$NOVA/kernel/manager/apk_sign.c" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
m = re.search(r'bool is_manager_apk\(char \*path\)\n\{\n(.*?)\n\}\n', s, flags=re.S)
if not m or 'EXPECTED_SIZE, EXPECTED_HASH' not in m.group(1):
    sys.exit("apk_sign.c: is_manager_apk() anchor moved")
body = "\t// op15r-nova-esports: official SukiSU Nova signing key only\n\treturn check_v2_signature(path, EXPECTED_SIZE, EXPECTED_HASH);"
s = s[:m.start(1)] + body + s[m.end(1):]
open(p, "w", encoding="utf-8").write(s)
print("is_manager_apk: restricted to SukiSU Nova signing key only")
PY
for h in 4359c171f325 56695cfa454a 484fcba6e6c4 b9ee6759de47; do
  ! grep -rq "$h" "$NOVA/kernel" || die "foreign manager signature $h still in Nova source"
done

# Fix upstream Nova bug on Linux 6.4+: struct selinux_state still exists in security.h
# (so KSU_COMPAT_HAS_SELINUX_STATE is set), but avc_has_perm() dropped the state arg in 6.4.
python3 - "$NOVA/kernel/include/util.h" <<'PY'
import sys
p = sys.argv[1]; s = open(p, encoding="utf-8").read()
old = "#if defined(KSU_COMPAT_HAS_SELINUX_STATE)\n#define ksu_avc_has_perm_compat(...) avc_has_perm(&selinux_state, __VA_ARGS__)\n"
new = "#if LINUX_VERSION_CODE < KERNEL_VERSION(6, 4, 0) && defined(KSU_COMPAT_HAS_SELINUX_STATE)\n#define ksu_avc_has_perm_compat(...) avc_has_perm(&selinux_state, __VA_ARGS__)\n"
if new in s:
    print("util.h: ksu_avc_has_perm_compat already guarded for Linux >= 6.4")
elif old in s:
    open(p, "w", encoding="utf-8").write(s.replace(old, new, 1))
    print("util.h: fixed ksu_avc_has_perm_compat 5-arg guard for Linux >= 6.4")
else:
    sys.exit("util.h: ksu_avc_has_perm_compat anchor moved")
PY

[ -e drivers/kernelsu ] && die "drivers/kernelsu already exists"
ln -s "$(realpath --relative-to=drivers "$NOVA/kernel")" drivers/kernelsu
printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> drivers/Makefile
[ "$(grep -c '^endmenu' drivers/Kconfig)" = 1 ] || die "drivers/Kconfig does not have exactly one endmenu"
sed -i '/^endmenu/i source "drivers/kernelsu/Kconfig"' drivers/Kconfig
grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig || die "Kconfig hook not inserted"

# --------------------------------------------------------------------------------------------------------
say "3/11 SUSFS v2.4.0 (gki-android16-6.12 @ ${SUSFS_PIN:0:8}, includes isolated-process fix)"
PATCH=50_add_susfs_in_gki-android16-6.12.patch
cp "$WORK/susfs4ksu/kernel_patches/fs/"*             fs/
cp "$WORK/susfs4ksu/kernel_patches/include/linux/"*  include/linux/
cp "$WORK/susfs4ksu/kernel_patches/$PATCH" .
# Nova builtin already carries KernelSU-side SUSFS glue (do NOT apply 10_enable_susfs_for_ksu.patch).
# Fix susfs4ksu missing no-op stubs for SUSFS_LOGI_RL/LOGE_RL when CONFIG_KSU_SUSFS_ENABLE_LOG=n:
python3 - fs/susfs.c <<'PYEOF'
import sys
p = sys.argv[1]; s = open(p, encoding='utf-8').read()
if 'SUSFS_LOGI_RL' in s and '#ifndef SUSFS_LOGI_RL' not in s:
    stub = """#ifndef SUSFS_LOGI_RL
#define SUSFS_LOGI_RL(fmt, ...)
#endif
#ifndef SUSFS_LOGE_RL
#define SUSFS_LOGE_RL(fmt, ...)
#endif

"""
    i = s.find('/* selinux hide */')
    if i < 0: i = s.find('static DEFINE_MUTEX(')
    if i < 0: sys.exit('fs/susfs.c: no anchor for SUSFS_LOG*_RL stubs')
    open(p, 'w', encoding='utf-8').write(s[:i] + stub + s[i:])
    print('added SUSFS_LOGI_RL/LOGE_RL stubs')
PYEOF
python3 "$WILD_SCRIPTS/susfs_guard_priority_helpers.py" fs/susfs.c
python3 "$WILD_SCRIPTS/susfs_restore_context.py" "$PATCH" "$PWD"
python3 "$WILD_SCRIPTS/apply_susfs_compat.py" "$PWD" "$PATCH"
python3 "$WILD_SCRIPTS/susfs_fdinfo_fanotify_arity.py" "$PWD"
if find . -name '*.rej' -not -path './.git/*' | grep -q .; then
  find . -name '*.rej' -not -path './.git/*' -exec cat {} +
  die "SUSFS patch left rejects"
fi
find . -name '*.orig' -not -path './.git/*' -delete
if grep -q 'VMA_PAD_START(' fs/proc/task_mmu.c && ! grep -qE 'pgsize_migration|define VMA_PAD_START' fs/proc/task_mmu.c; then
  sed -i '1a #ifndef VMA_PAD_START\n#define VMA_PAD_START(vma) ((vma)->vm_end)\n#endif' fs/proc/task_mmu.c
  echo "added VMA_PAD_START fallback"
fi
rm -f "$PATCH"
missing=0
for sym in $(grep -rhoE '\bksu_[a-z0-9_]+\(' fs kernel include/linux drivers/input 2>/dev/null | tr -d '(' | sort -u); do
  grep -rqE "\b${sym}\b" "$NOVA/kernel" || { echo "UNRESOLVED: $sym called by SUSFS hooks but missing from Nova"; missing=1; }
done
[ "$missing" = 0 ] || die "Nova does not provide every hook SUSFS calls"

# --------------------------------------------------------------------------------------------------------
say "4/11 Stealth hardening: hide /dev/socket/adbd & @jdwp-control from user apps"
if [ "${WITH_HIDE_ADB:-true}" = true ]; then
  python3 "$HERE/scripts/apply-hide-adb-jdwp.py" "$PWD"
else
  echo "skipped (WITH_HIDE_ADB=false)"
fi

# --------------------------------------------------------------------------------------------------------
say "5/11 NoMount (@ ${NOMOUNT_PIN:0:8})"
[ ! -e fs/nomount ] || die "fs/nomount already exists"
retry git clone -q --no-checkout "$NOMOUNT_REPO" NoMount
git -C NoMount fetch -q --depth=1 origin "$NOMOUNT_PIN"
git -C NoMount checkout -q --detach "$NOMOUNT_PIN"
curl -fsSL --retry 5 --retry-all-errors -o "$WORK/nomount-setup.sh" \
  "https://raw.githubusercontent.com/maxsteeel/nomount/$NOMOUNT_PIN/kernel/setup.sh"
sh "$WORK/nomount-setup.sh" "$NOMOUNT_PIN"
[ -L fs/nomount ] || die "NoMount setup did not create fs/nomount symlink"
[ "$(git -C NoMount rev-parse HEAD)" = "$NOMOUNT_PIN" ] || die "NoMount moved off its pin"
grep -q 'nomount' fs/Makefile && grep -q 'nomount' fs/Kconfig || die "NoMount not wired into fs/Makefile and fs/Kconfig"

# --------------------------------------------------------------------------------------------------------
say "6/11 Baseband Guard (@ ${BBG_PIN:0:8})"
clone_at "$BBG_REPO" "$KROOT/Baseband-guard" "$BBG_PIN"
( cd "$KROOT"
  curl -fsSL --retry 5 --retry-all-errors -o "$WORK/bbg-setup.sh" \
    "https://raw.githubusercontent.com/vc-teahouse/Baseband-guard/$BBG_PIN/setup.sh"
  sh "$WORK/bbg-setup.sh" "$BBG_PIN" )
[ "$(git -C "$KROOT/Baseband-guard" rev-parse HEAD)" = "$BBG_PIN" ] || die "Baseband Guard moved off its pin"
sed -i '/^config LSM$/,/^help$/{ /^[[:space:]]*default/ { /baseband_guard/! s/selinux/selinux,baseband_guard/ } }' security/Kconfig
grep -q 'baseband_guard' security/Kconfig || die "baseband_guard missing from default CONFIG_LSM"
# Static LSM slot allocation so bpf LSM is not dropped at boot (6 LSMs total)
python3 - include/linux/lsm_count.h <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
if "BBG_ENABLED" in s:
    sys.exit(0)
block = ("#if IS_ENABLED(CONFIG_BBG)\n#define BBG_ENABLED 1,\n#else\n#define BBG_ENABLED\n#endif\n\n")
anchor = "/*\n *  There is a trailing comma"
if s.count(anchor) != 1 or s.count("\t\tCAPABILITIES_ENABLED\t\\\n") != 1:
    sys.exit("lsm_count.h anchors moved")
s = s.replace(anchor, block + anchor, 1)
s = s.replace("\t\tCAPABILITIES_ENABLED\t\\\n", "\t\tCAPABILITIES_ENABLED\t\\\n\t\tBBG_ENABLED\t\t\\\n", 1)
open(p, "w").write(s)
PY
grep -q 'BBG_ENABLED		\\' include/linux/lsm_count.h || die "lsm_count.h not patched"

# --------------------------------------------------------------------------------------------------------
say "7/11 NTSync"
rm -f include/uapi/linux/ntsync.h drivers/misc/ntsync.c
apply_patch "$WP/ntsync/ntsync_compat_android16-6.12.patch"
apply_patch "$WP/ntsync/ntsync_base.patch"
if grep -qE '^\s*depends on BROKEN' drivers/misc/Kconfig; then
  python3 - drivers/misc/Kconfig <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
m = re.search(r'(config NTSYNC\n(?:\t.*\n|\n(?=\t))*)', s)
if not m: sys.exit("config NTSYNC block not found")
blk = m.group(1); new = blk.replace("\tdepends on BROKEN\n", "")
if blk == new: sys.exit("NTSYNC block has no 'depends on BROKEN'")
open(p, "w").write(s.replace(blk, new, 1))
PY
fi
need_symbol NTSYNC

# --------------------------------------------------------------------------------------------------------
say "8/11 Unicode bypass fix & IPv6 NAT /proc/config.gz stealth"
if [ "${WITH_UNICODE:-true}" = true ]; then
  apply_patch "$WP/unicode_bypass_fix_6.1+.patch"
else
  echo "unicode fix skipped (WITH_UNICODE=false)"
fi
apply_patch "$WP/IPv6_NAT_FIX.patch"

# --------------------------------------------------------------------------------------------------------
say "9/11 Full-LTO controlled cross-TU inline budget (boot-safe <= 47 MiB, i-cache friendly)"
if [ "${LTO:-full}" = full ]; then
  INLINE="${FULL_LTO_INLINE:-5}"
  HINT="${FULL_LTO_INLINE_HINT:-15}"
  [ "$INLINE" = 0 ] && HINT=0
  grep -q '^KBUILD_LDFLAGS += -mllvm -import-instr-limit=5$' Makefile || die "Makefile: import-instr-limit line not found"
  sed -i "/^KBUILD_LDFLAGS += -mllvm -import-instr-limit=5\$/a ifdef CONFIG_LTO_CLANG_FULL\\nKBUILD_LDFLAGS += -mllvm -inline-threshold=${INLINE} -mllvm -inlinehint-threshold=${HINT} -mllvm -hot-callsite-threshold=${HINT}\\nendif" Makefile
  grep -q "inline-threshold=${INLINE}" Makefile || die "full-LTO inline cap not applied"
  echo "full LTO: inline-threshold=${INLINE}, inlinehint/hot-callsite=${HINT}"
fi

# --------------------------------------------------------------------------------------------------------
say "10/11 GKI module list & Full-LTO C ashmem driver swap"
python3 "$WILD_SCRIPTS/cifs_modules_fix.py" "$PWD" fs/netfs/netfs.ko

if [ "${LTO:-full}" != none ]; then
  echo "LTO=$LTO: Rust disabled, dropping rust_binder.ko and swapping in verified C ashmem"
  python3 "$WILD_SCRIPTS/cifs_modules_fix.py" "$PWD" drivers/android/binder/rust_binder.ko

  PIXEL=gki/aarch64/symbols/pixel
  [ -f "$PIXEL" ] || die "$PIXEL not found"
  sed -i -E '/^[[:space:]]*(RUST_BINDER_LAYOUT|__(traceiter|tracepoint)_android_vh_rust_binder_[a-z_]+)[[:space:]]*$/d' "$PIXEL"
  ! grep -qE 'rust_binder|RUST_BINDER' "$PIXEL" || die "Rust binder symbols still in $PIXEL"

  ASH=drivers/staging/android
  AC="$HERE/scripts/ashmem-c"
  for f in ashmem.rs ashmem_range.rs ashmem_shrinker.rs ashmem_toggle.rs shmem.rs ashmem_exports.c; do
    [ -f "$ASH/$f" ] || die "$ASH/$f missing: unexpected ashmem layout"
  done
  [ "$(sha256sum < "$AC/ashmem.c" | cut -d' ' -f1)" = 63bd518d3e739ae6a190b4fc8ebf9359c8745d5e579c6cdf562a8c8776f56089 ] || die "ashmem.c checksum mismatch"
  [ "$(sha256sum < "$AC/ashmem.h" | cut -d' ' -f1)" = 94fef78c005a36c16a298a293b28f2a999cce016ce8399818f60b9ed9ea3a4f1 ] || die "ashmem.h checksum mismatch"
  [ "$(sha256sum < "$ASH/uapi/ashmem.h" | cut -d' ' -f1)" = 32e4a2b6f0430e6607e36a1331c1d73661a1cd5e74262928bcbb4005ba571516 ] || die "uapi/ashmem.h mismatch"
  rm -f "$ASH/ashmem.rs" "$ASH/ashmem_range.rs" "$ASH/ashmem_shrinker.rs" "$ASH/ashmem_toggle.rs" "$ASH/shmem.rs" "$ASH/ashmem_exports.c"
  cp "$AC/ashmem.c" "$AC/ashmem.h" "$ASH/"
  cat "$AC/ashmem_exports.inc" >> "$ASH/ashmem.c"
  grep -q '^	depends on SHMEM && RUST$' "$ASH/Kconfig" || die "$ASH/Kconfig: ASHMEM dependency line not found"
  sed -i 's/^	depends on SHMEM && RUST$/	depends on SHMEM/' "$ASH/Kconfig"
  printf '%s\n' '# SPDX-License-Identifier: GPL-2.0' 'ccflags-y += -I$(src)			# needed for trace events' '' 'obj-$(CONFIG_ASHMEM)		+= ashmem.o' > "$ASH/Makefile"
  echo "ashmem: C driver (android16-6.12-2025-12_r63) + exports installed"
fi

# --------------------------------------------------------------------------------------------------------
say "11/11 Audited Competitive PUBG Esports patches (frame pacing, I/O, socket headroom, zero ABI risk)"
if [ "${WITH_TUNING:-true}" != true ]; then
  echo "skipped (WITH_TUNING=false)"
else
  for p in disable_cache_hot_buddy adjust_cpu_scan_order \
           increase_sk_mem_packets \
           reduce_cache_pressure f2fs_reduce_congestion f2fs_enlarge_min_fsync_blocks \
           minimise_wakeup_time reduce_freeze_timeout reduce_pci_pme_wakeups silence_irq_cpu_logspam; do
    echo "-- $p"
    apply_patch "$WP/$p.patch" -F3
  done

  echo "-- clear_page_16bytes_align"
  sed 's/SYM_FUNC_START_PI(clear_page)/SYM_FUNC_START_PI(__pi_clear_page)/' "$WP/clear_page_16bytes_align.patch" > "$WORK/clear_page.patch"
  grep -q '__pi_clear_page' arch/arm64/lib/clear_page.S || die "arch/arm64/lib/clear_page.S missing __pi_clear_page"
  apply_patch "$WORK/clear_page.patch" -F3
fi

say "integration finished cleanly"
git -C "$K" status --short | head -60 || true
