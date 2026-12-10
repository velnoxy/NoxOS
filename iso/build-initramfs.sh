#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

usage() {
    printf 'Kullanım: build-initramfs.sh ROOTFS ÇIKTI.img [--microcode ARŞİV ...]\n' >&2
    exit 1
}

[[ $# -ge 2 ]] || usage
rootfs=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
shift 2

microcode_archives=()
while [[ $# -gt 0 ]]; do
    case $1 in
        --microcode)
            [[ $# -ge 2 ]] || usage
            shift
            while [[ $# -gt 0 && $1 != --* ]]; do
                microcode_archives+=("$(realpath -e -- "$1")")
                shift
            done
            ;;
        *)
            usage
            ;;
    esac
done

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

copy_target_libs() {
    local binary=$1
    local libraries
    libraries=$("$loader" --inhibit-cache --library-path "$rootfs/usr/lib" --list "$binary")
    while read -r library path; do
        [[ $path == "$rootfs/"* ]] || die "$binary için hedef dışı kitaplık: $library → $path"
        [[ $library != /* ]] || continue
        local resolved
        resolved=$(realpath -e -- "$path")
        [[ $resolved == "$rootfs/"* ]] || die "Kitaplık hedef dışına işaret ediyor: $library"
        install -m 0644 "$resolved" "$tree/usr/lib/$library"
    done < <(awk '$2 == "=>" {print $1, $3}' <<< "$libraries")
}

for tool in bash mkdir mount umount findfs sleep switch_root sha256sum; do
    executable=$rootfs/usr/bin/$tool
    if [[ ! -e $executable ]]; then executable=$rootfs/usr/sbin/$tool; fi
    executable=$(realpath -e -- "$executable")
    [[ $executable == "$rootfs/"* && -x $executable ]] || die "Hedef aracı bulunamadı: $tool"
    install -m 0755 "$executable" "$tree/bin/$tool"
    copy_target_libs "$executable"
done

# Hedef kökte Plymouth varsa erken boot teması ve yapılandırması da initramfs'e alınır.
if [[ -x $rootfs/usr/sbin/plymouthd && -d $rootfs/usr/share/plymouth/themes/noxos ]]; then
    mkdir -p -- "$tree/usr/sbin" "$tree/usr/share/plymouth/themes/noxos" "$tree/etc/plymouth"
    install -m 0755 "$rootfs/usr/sbin/plymouthd" "$tree/usr/sbin/plymouthd"
    copy_target_libs "$rootfs/usr/sbin/plymouthd"
    cp -a -- "$rootfs/usr/share/plymouth/themes/noxos/." "$tree/usr/share/plymouth/themes/noxos/"
    if [[ -f $rootfs/etc/plymouth/plymouthd.conf ]]; then
        install -m 0644 "$rootfs/etc/plymouth/plymouthd.conf" "$tree/etc/plymouth/plymouthd.conf"
    fi
fi

# Açıkça verilmediyse hedef kökteki erken mikrokod CPIO arşivlerini algıla.
if [[ ${#microcode_archives[@]} -eq 0 ]]; then
    for candidate in "$rootfs/boot/intel-ucode.img" "$rootfs/boot/amd-ucode.img"; do
        if [[ -f $candidate && -s $candidate ]]; then
            microcode_archives+=("$candidate")
        fi
    done
fi

(cd -- "$tree" && find . -print0 | sort -z | cpio --quiet --null -o -H newc --owner=0:0 | gzip -n) > "$work/rootfs.cpio.gz"
if [[ ${#microcode_archives[@]} -gt 0 ]]; then
    cat -- "${microcode_archives[@]}" "$work/rootfs.cpio.gz" > "$work/initramfs.img"
else
    mv -T -- "$work/rootfs.cpio.gz" "$work/initramfs.img"
fi
mv -T -- "$work/initramfs.img" "$output"
printf 'Initramfs hazır: %s\n' "$output"
