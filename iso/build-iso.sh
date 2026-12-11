#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $# == 4 ]] || die 'Kullanım: build-iso.sh ROOTFS KERNEL INITRAMFS ÇIKTI.iso'
rootfs=$(realpath -e -- "$1")
kernel=$(realpath -e -- "$2")
initramfs=$(realpath -e -- "$3")
output=$(realpath -m -- "$4")

[[ $rootfs != / ]] || die 'Host kökü ISO girdisi olamaz.'
if [[ -d $rootfs ]]; then
    [[ -x $rootfs/sbin/init || -L $rootfs/sbin/init ]] || die 'Kök dosya sisteminde /sbin/init gerekli.'
else
    [[ -f $rootfs && -s $rootfs ]] && unsquashfs -s "$rootfs" > /dev/null ||
        die 'Kök dosya sistemi dizini veya geçerli SquashFS gerekli.'
fi
[[ -f $kernel && -s $kernel && -f $initramfs && -s $initramfs ]] || die 'Kernel ve initramfs dosyaları gerekli.'
[[ $output == *.iso && $output != "$rootfs/"* ]] || die 'ISO, rootfs dışında bir .iso dosyası olmalı.'
for input in "$rootfs" "$kernel" "$initramfs"; do
    [[ $input != "$output" && $input != "$output.sha256" ]] || die 'Çıktı, girdi dosyasının üzerine yazamaz.'
done
for platform in i386-pc x86_64-efi; do
    [[ -f /usr/lib/grub/$platform/modinfo.sh ]] || die "GRUB platformu eksik: $platform"
done

output_dir=$(dirname -- "$output")
mkdir -p -- "$output_dir"
stage=$(mktemp -d -- "$output_dir/.noxos-iso.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
tree=$stage/tree
mkdir -p -- "$tree/boot/grub" "$tree/live"
cp -- "$kernel" "$tree/boot/vmlinuz"
cp -- "$initramfs" "$tree/boot/initramfs.img"

cat > "$tree/boot/grub/grub.cfg" <<'EOF'
set timeout=5
menuentry 'NoxOS Live' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz modprobe.blacklist=nouveau console=ttyS0,115200 console=tty0
    initrd /boot/initramfs.img
}
menuentry 'NoxOS Live (NVIDIA proprietary driver)' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz modprobe.blacklist=nouveau noxos.gpu=nvidia nvidia-drm.modeset=1 nvidia-drm.fbdev=1 console=ttyS0,115200 console=tty0
    initrd /boot/initramfs.img
}
menuentry 'NoxOS Live (All GPU Drivers incl. nouveau, experimental)' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz console=ttyS0,115200 console=tty0
    initrd /boot/initramfs.img
}
menuentry 'NoxOS Live (Plymouth Graphical)' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz quiet splash modprobe.blacklist=nouveau console=tty0
    initrd /boot/initramfs.img
}
menuentry 'NoxOS Live (Verify Media Integrity)' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz noxos.verify=1 console=ttyS0,115200 console=tty0
    initrd /boot/initramfs.img
}
menuentry 'NoxOS Live (Rescue Mode)' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz noxos.rescue=1 systemd.unit=rescue.target console=tty0
    initrd /boot/initramfs.img
}
menuentry 'NoxOS Live (Safe Graphics)' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz noxos.safe_graphics=1 nomodeset console=tty0
    initrd /boot/initramfs.img
}
EOF

if [[ -d $rootfs ]]; then
    mksquashfs "$rootfs" "$tree/live/filesystem.squashfs" -comp zstd -noappend -one-file-system -wildcards \
        -e 'dev/*' 'proc/*' 'sys/*' 'run/*'
else
    cp -- "$rootfs" "$tree/live/filesystem.squashfs"
fi
(cd -- "$tree/live" && sha256sum filesystem.squashfs > filesystem.sha256)
grub-mkrescue -o "$stage/image.iso" "$tree" -volid NOXOS_LIVE
boot_report=$(xorriso -indev "$stage/image.iso" -report_el_torito plain 2>&1)
[[ $boot_report =~ El[[:blank:]]Torito[[:blank:]]boot[[:blank:]]img.*BIOS ]] &&
    [[ $boot_report =~ El[[:blank:]]Torito[[:blank:]]boot[[:blank:]]img.*UEFI ]] ||
    die 'ISO hem BIOS hem UEFI önyükleme girdisi içermeli.'

digest=$(sha256sum < "$stage/image.iso")
printf '%s  %s\n' "${digest%% *}" "$(basename -- "$output")" > "$stage/image.sha256"
mv -T -- "$stage/image.iso" "$output"
mv -T -- "$stage/image.sha256" "$output.sha256"
