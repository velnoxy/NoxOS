#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $# == 2 ]] || die 'Kullanım: build-initramfs.sh ROOTFS ÇIKTI.img'
rootfs=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
[[ $rootfs != / && -d $rootfs && $output != "$rootfs/"* ]] ||
    die 'Initramfs için ayrı kök dosya sistemi ve çıktı dizini gerekli.'
loader=$(realpath -e -- "$rootfs/lib64/ld-linux-x86-64.so.2")
[[ $loader == "$rootfs/"* && -x $loader ]] || die 'Hedef x86-64 yükleyicisi bulunamadı.'
source_dir=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")

parent=$(dirname -- "$output")
mkdir -p -- "$parent"
work=$(mktemp -d -- "$parent/.noxos-initramfs.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
tree=$work/root
mkdir -p -- "$tree"/{bin,dev,etc,lib64,proc,run,sys,usr/lib}
ln -s usr/lib "$tree/lib"
ln -s bash "$tree/bin/sh"
ln -s /proc/self/mounts "$tree/etc/mtab"
install -m 0755 "$source_dir/live-init.sh" "$tree/init"
install -m 0755 "$loader" "$tree/lib64/ld-linux-x86-64.so.2"

for tool in bash mkdir mount findfs sleep switch_root; do
    executable=$rootfs/usr/bin/$tool
    if [[ ! -e $executable ]]; then executable=$rootfs/usr/sbin/$tool; fi
    executable=$(realpath -e -- "$executable")
    [[ $executable == "$rootfs/"* && -x $executable ]] || die "Hedef aracı bulunamadı: $tool"
    install -m 0755 "$executable" "$tree/bin/$tool"

    libraries=$("$loader" --inhibit-cache --library-path "$rootfs/usr/lib" --list "$executable")
    while read -r library path; do
        [[ $path == "$rootfs/"* ]] || die "$tool için hedef dışı kitaplık: $library → $path"
        [[ $library != /* ]] || continue
        resolved=$(realpath -e -- "$path")
        [[ $resolved == "$rootfs/"* ]] || die "Kitaplık hedef dışına işaret ediyor: $library"
        install -m 0644 "$resolved" "$tree/usr/lib/$library"
    done < <(awk '$2 == "=>" {print $1, $3}' <<< "$libraries")
done

(cd -- "$tree" && find . -print0 | sort -z | cpio --quiet --null -o -H newc --owner=0:0 | gzip -n) > "$work/initramfs.img"
mv -T -- "$work/initramfs.img" "$output"
printf 'Initramfs hazır: %s\n' "$output"
