#!/bin/bash
set -euo pipefail
export LC_ALL=C

[[ $# == 4 ]] || {
    printf 'Kullanım: test-boot.sh KERNEL MODÜL_KÖKÜ SÜRÜM ÇIKTI_DİZİNİ\n' >&2
    exit 1
}
kernel=$(realpath -e -- "$1")
modules_root=$(realpath -e -- "$2")
release=$3
output=$(realpath -m -- "$4")
source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
initramfs=$work/initramfs
rootfs=$work/rootfs
mkdir -p -- "$initramfs/bin" "$initramfs/modules" "$rootfs/bin" "$rootfs/sbin" "$output"
install -m 0755 "$(command -v busybox)" "$initramfs/bin/busybox"
install -m 0755 "$source_dir/live-init.sh" "$initramfs/init"
for applet in sh mkdir mount findfs sleep switch_root insmod; do
    ln -s busybox "$initramfs/bin/$applet"
done

# QEMU CD-ROM, live filesystems and any dependencies of the installed kernel.
printf '#!/bin/sh\nset -e\n' > "$initramfs/load-modules"
for module in ata_piix ahci sr_mod isofs loop squashfs overlay; do
    dependencies=$(modprobe -d "$modules_root" -S "$release" --show-depends "$module")
    while read -r action path _; do
        [[ $action == insmod ]] || continue
        name=${path##*/}
        target=$initramfs/modules/${name%%.ko*}.ko
        [[ -e $target ]] && continue
        case $name in
            *.ko) cp -- "$path" "$target" ;;
            *.ko.zst) zstd -dc -- "$path" > "$target" ;;
            *.ko.xz) xz -dc -- "$path" > "$target" ;;
            *.ko.gz) gzip -dc -- "$path" > "$target" ;;
            *) printf 'Bilinmeyen modül biçimi: %s\n' "$name" >&2; exit 1 ;;
        esac
        printf 'insmod /modules/%s\n' "${target##*/}" >> "$initramfs/load-modules"
    done <<< "$dependencies"
done
chmod 0755 "$initramfs/load-modules"
(cd "$initramfs" && find . -print0 | cpio --null -o -H newc | gzip -n) > "$work/initramfs.img"

cp -- "$initramfs/bin/busybox" "$rootfs/bin/busybox"
ln -s busybox "$rootfs/bin/sh"
cat > "$rootfs/sbin/init" <<'EOF'
#!/bin/sh
if [ -b /dev/sr0 ] && [ -d /sys/class ] && [ -r /proc/mounts ] &&
   [ -f /run/noxos/live/media/live/filesystem.squashfs ] &&
   /bin/busybox touch /overlay-write-test; then
    echo NOXOS_LIVE_SMOKE_OK > /dev/ttyS0
fi
exec /bin/busybox poweroff -f
EOF
chmod 0755 "$rootfs/sbin/init"
iso=$output/noxos-smoke.iso
bash "$source_dir/build-iso.sh" "$rootfs" "$kernel" "$work/initramfs.img" "$iso"
(cd "$output" && sha256sum -c noxos-smoke.iso.sha256)
bash "$source_dir/check-qemu-live.sh" "$iso" "$output" NOXOS_LIVE_SMOKE_OK
