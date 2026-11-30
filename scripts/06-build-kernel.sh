#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID != 0 && $(uname -sm) == 'Linux x86_64' ]] || die 'Ayrıcalıksız Linux x86_64 derleme kullanıcısı gerekli.'
[[ $# == 2 || ( $# == 3 && $3 == --configure-only ) || ( $# == 4 && $3 == --install-modules ) ]] ||
    die 'Kullanım: 06-build-kernel.sh KAYNAK ÇIKTI [--configure-only | --install-modules HEDEF_KÖK]'
archive=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
mode=${3:-}
mod_root=${4:-}
if [[ $mode == --install-modules ]]; then
    mod_root=$(realpath -m -- "$mod_root")
    [[ $mod_root != / ]] || die 'Modül kurulum hedefi / olamaz.'
fi
[[ $output != / ]] || die 'Çıktı ayrı bir derleme dizini olmalı.'
scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
config=$scripts/../configs/kernel/live-x86_64.config
version=6.16.1

expected=$(awk -v name="linux-$version.tar.xz" '$2 == name { print $1 }' \
    "$scripts/../sources/lfs-12.4-systemd/toolchain.sha256")
actual=$(sha256sum < "$archive")
[[ ${actual%% *} == "$expected" ]] || die 'Linux kaynak dosyasının SHA-256 değeri uyuşmuyor.'
jobs=${NOXOS_KERNEL_JOBS:-$(nproc)}
[[ $jobs =~ ^[1-9][0-9]*$ ]] || die 'NOXOS_KERNEL_JOBS pozitif bir sayı olmalı.'

mkdir -p -- "$output"
exec 9> "$output/.kernel.lock"
flock -n 9 || die 'Bu dizinde başka bir kernel derlemesi çalışıyor.'
source=$output/linux-$version
out_of_tree=$output/obj
if [[ ! -d $source ]]; then
    extraction=$(mktemp -d -- "$output/.linux-source.XXXXXXXX")
    trap 'rm -rf -- "$extraction"' EXIT
    tar -xf "$archive" -C "$extraction"
    mv -T -- "$extraction/linux-$version" "$source"
fi
mkdir -p -- "$out_of_tree"
build=(make -C "$source" O="$out_of_tree" ARCH=x86_64)
"${build[@]}" x86_64_defconfig
(cd -- "$out_of_tree" && bash "$source/scripts/kconfig/merge_config.sh" -m -O "$out_of_tree" .config "$config")
"${build[@]}" olddefconfig
while IFS= read -r setting; do
    grep -Fxq -- "$setting" "$out_of_tree/.config" || die "Kernel yapılandırması isteği karşılanmadı: $setting"
done < <(grep '^CONFIG_' "$config")
printf 'Canlı açılış kernel yapılandırması doğrulandı.\n'

if [[ $mode == --configure-only ]]; then exit 0; fi
printf 'Kernel derleniyor (günlük: %s/kernel.log)\n' "$output"
if ! "${build[@]}" -j "$jobs" bzImage modules > "$output/kernel.log" 2>&1; then
    tail -n 35 "$output/kernel.log" >&2
    exit 1
fi
release=$("${build[@]}" -s --no-print-directory kernelrelease)
[[ $release == "$version-noxos" ]] || die "Beklenmeyen kernel sürümü: $release"
install -m 0644 "$out_of_tree/arch/x86/boot/bzImage" "$output/vmlinuz-$release"
install -m 0644 "$out_of_tree/.config" "$output/config-$release"
if [[ $mode == --install-modules ]]; then
    mkdir -p -- "$mod_root"
    "${build[@]}" INSTALL_MOD_PATH="$mod_root" modules_install >> "$output/kernel.log" 2>&1
fi
(cd -- "$output" && sha256sum "vmlinuz-$release" "config-$release" > "$release.sha256")
printf 'Kernel hazır: %s/vmlinuz-%s\n' "$output" "$release"
