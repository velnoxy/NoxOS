#!/bin/bash
# Hyprland + Caelestia masaüstüyle açılan canlı ISO üretir.
# Kullanım: build-live-desktop-iso.sh DERLEME_KÖKÜ KERNEL SÜRÜM MODÜL_KÖKÜ ÇIKTI_DİZİNİ
#   (KERNEL: vmlinuz, SÜRÜM: 6.16.1-noxos, MODÜL_KÖKÜ: --install-modules çıktısı)
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 5 ]] || die 'Kullanım: build-live-desktop-iso.sh DERLEME_KÖKÜ KERNEL SÜRÜM MODÜL_KÖKÜ ÇIKTI_DİZİNİ (root)'
build_root=$(realpath -e -- "$1")
kernel=$(realpath -e -- "$2")
release=$3
mod_root=$(realpath -e -- "$4")
output=$(realpath -m -- "$5")
source_dir=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
scripts=$source_dir/../scripts
configs=$source_dir/../configs
[[ -f $build_root/.noxos-build-root ]] || die 'Geçerli bir derleme kökü gerekli.'

mkdir -p -- "$output"
stage=$output/live-rootfs
[[ -e $stage ]] && die "Önceki hazırlık duruyor, silin: $stage"

bash "$scripts/07-stage-live-rootfs.sh" "$build_root" "$stage"
bash "$scripts/08-install-configs.sh" "$stage" --profile caelestia --live
bash "$scripts/14-stage-live-desktop.sh" "$stage"

# Çekirdek modülleri (GPU sürücüleri dahil) ve bağımlılık dizini.
src_mods=$mod_root/lib/modules/$release
[[ -d $src_mods ]] || src_mods=$mod_root/usr/lib/modules/$release
[[ -d $src_mods ]] || die "Çekirdek modülleri bulunamadı: $mod_root"
mkdir -p -- "$stage/usr/lib/modules"
rm -rf -- "$stage/usr/lib/modules/$release"
cp -a -- "$src_mods" "$stage/usr/lib/modules/$release"
[[ -f $stage/usr/lib/modules/$release/modules.dep ]] || chroot "$stage" /usr/sbin/depmod -a "$release"

bash "$source_dir/build-initramfs.sh" "$stage" "$output/initramfs.img"
bash "$source_dir/build-iso.sh" "$stage" "$kernel" "$output/initramfs.img" "$output/noxos-live-desktop.iso"
printf 'Canlı masaüstü ISO hazır: %s\n' "$output/noxos-live-desktop.iso"
