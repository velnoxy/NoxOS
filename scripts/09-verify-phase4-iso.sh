#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 4 && $3 =~ ^[A-Za-z0-9._+-]+$ ]] ||
    die 'Kullanım: 09-verify-phase4-iso.sh DERLEME_KÖKÜ KERNEL KERNEL_SÜRÜMÜ ÇIKTI_DİZİNİ'

build_root=$(realpath -e -- "$1")
kernel=$(realpath -e -- "$2")
release=$3
output=$(realpath -m -- "$4")
scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
repo=$(realpath -e -- "$scripts/..")

[[ -f $build_root/sources/.final-system/verified ]] ||
    die 'Faz 4 henüz tamamlanmadı (sources/.final-system/verified eksik).'

mkdir -p -- "$output"
rootfs=$output/live-rootfs
specs=$output/rpm-base-specs
systemd_out=$output/systemd-boot
rm -rf -- "$rootfs" "$specs" "$systemd_out"

bash "$scripts/07-stage-live-rootfs.sh" "$build_root" "$rootfs"
bash "$scripts/08-install-configs.sh" "$rootfs" --profile caelestia --live
python3 -B "$repo/packaging/rpm/generate_base_specs.py" \
    --order "$repo/sources/lfs-12.4-systemd/final-system-order.txt" \
    --state-dir "$build_root/sources/.final-system" \
    --output-dir "$specs"
bash "$repo/iso/test-systemd-boot.sh" "$rootfs" "$kernel" "$release" "$systemd_out"

printf 'Faz 4 systemd canlı ISO ve RPM sahiplik doğrulaması tamamlandı: %s\n' "$output"
