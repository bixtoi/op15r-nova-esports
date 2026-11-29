# op15r-nova-esports

Competitive PUBG Mobile / BGMI Full-LTO GKI kernel build pipeline for the **OnePlus 15R (`CPH2767`)**.

## Target Device Baseline

- **Device:** OnePlus 15R (`CPH2767`, `CPH2767_17.0.0.106(EX01)`, slot `_b`)
- **Stock Kernel Tree:** Google GKI `common-android16-6.12-2026-03`, tag `android16-6.12-2026-03_r54` (`242e1a07f878`, Linux `6.12.69`)
- **Modules & LSMs:** 682 vendor modules, 6 LSMs (`capability,landlock,safesetid,selinux,baseband_guard,bpf`), `/dev/ashmem`, `/dev/ntsync`

## Stack & Highlights

- **Root:** Live Forgejo SukiSU Nova (`shirkneko/SukiSU`, `builtin` @ `57f6030c`, `35115-6`, KPM enabled, restricted to official SukiSU Nova manager signing key only) + matched CNB Release Manager APK (`a5c8621f`)
- **Stealth:** SUSFS v2.4.0 (`936738f9`, isolated-process fix, logging off), CFI-safe `/dev/socket/adbd` & `@jdwp-control` hiding, WildKernels Unicode bypass fix, IPv6 NAT `/proc/config.gz` stealth
- **Modules & Features:** NoMount (`87b05967`), Baseband Guard (`48d9fdea`), NTSync, Full-LTO verified Google C `ashmem` driver with OnePlus vendor exports & `ashmem_memfd_ioctl`
- **Full Clang LTO (Boot-Safe):** Cross-TU inline budget capped (`inline=5`, `hint=15`) with hard `<= 47.0 MiB` `image_size` safety gate
- **Competitive Esports Networking & Tuning:** BBR congestion control + `fq_codel` default qdisc (`fq`, `cake`, `pie`, `fq_pie`, WireGuard, full `ip_set`, IPv6 NAT, CIFS) + audited scheduler/I/O/socket patches

## Build via GitHub Actions

Trigger **Actions -> Build OP15R Nova Esports Kernel (OnePlus 15R)**:
- `stage=dry-run`: sync source, integrate patches, verify every option in `config/required.txt` (~10 min)
- `stage=build`: full compile + `verify.sh` + AnyKernel3 zip artifact
- `stage=release`: full build + publish prerelease tagged to exact commit SHA
