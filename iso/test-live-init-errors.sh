#!/bin/bash
set -euo pipefail
export LC_ALL=C

[[ $# == 3 ]] || {
    printf 'Kullanım: test-live-init-errors.sh KERNEL INITRAMFS ÇIKTI\n' >&2
    exit 1
}
kernel=$(realpath -e -- "$1")
initramfs=$(realpath -e -- "$2")
output=$(realpath -m -- "$3")
mkdir -p -- "$output"
work=$(mktemp -d -- "$output/.noxos-err-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

tree=$work/tree
mkdir -p -- "$tree/boot/grub" "$tree/live"
cp -- "$kernel" "$tree/boot/vmlinuz"
cp -- "$initramfs" "$tree/boot/initramfs.img"
cat > "$tree/boot/grub/grub.cfg" <<'EOF'
set timeout=1
menuentry 'NoxOS Missing SquashFS Test' {
    search --no-floppy --label NOXOS_LIVE --set=root
    linux /boot/vmlinuz console=ttyS0,115200 console=tty0
    initrd /boot/initramfs.img
}
EOF

grub-mkrescue -o "$output/noxos-missing-squashfs.iso" "$tree" -volid NOXOS_LIVE > /dev/null 2>&1

log=$output/missing-squashfs-bios.log
: > "$log"
qemu-system-x86_64 -machine pc,accel=tcg -m 512 -display none -serial "file:$log" \
    -nic none -no-reboot -boot d -cdrom "$output/noxos-missing-squashfs.iso" &
qemu_pid=$!
trap 'kill "$qemu_pid" 2>/dev/null || true; wait "$qemu_pid" 2>/dev/null || true; rm -rf -- "$work"' EXIT

expected='[NoxOS] Canlı medyada filesystem.squashfs bulunamadı.'
deadline=$((SECONDS + 60))
found=0
while (( SECONDS < deadline )); do
    if grep -Fxq -- "$expected" < <(tr -d '\r' < "$log" 2>/dev/null || true); then
        found=1
        break
    fi
    if ! kill -0 "$qemu_pid" 2>/dev/null; then
        break
    fi
    sleep 1
done

# Hata kabuğunun panik yapmadan ayakta kaldığını doğrula.
sleep 1
kill -0 "$qemu_pid" 2>/dev/null || {
    tail -n 60 "$log" >&2
    printf '[HATA] Qemu hata kabuğu erken kapandı.\n' >&2
    exit 1
}
kill "$qemu_pid" 2>/dev/null || true
wait "$qemu_pid" 2>/dev/null || true

(( found == 1 )) || {
    tail -n 60 "$log" >&2
    printf '[HATA] Beklenen canlı kurtarma mesajı bulunamadı.\n' >&2
    exit 1
}
printf 'Eksik SquashFS hata kabuğu ve mesajı QEMU BIOS altında doğrulandı.\n'
