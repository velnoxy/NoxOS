#!/bin/bash
set -euo pipefail
export LC_ALL=C

[[ $# == 3 ]] || { printf 'Kullanım: check-qemu-live.sh ISO LOG_DİZİNİ AÇILIŞ_İŞARETİ\n' >&2; exit 1; }
iso=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
marker=$3
mkdir -p -- "$output"
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
firmware=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}
firmware_vars=${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}
[[ -r $firmware ]] || { printf 'OVMF firmware bulunamadı: %s\n' "$firmware" >&2; exit 1; }
cp -- "$firmware_vars" "$work/uefi-vars.fd"

for boot_mode in bios uefi; do
    options=()
    if [[ $boot_mode == uefi ]]; then
        options=(
            -drive "if=pflash,unit=0,format=raw,readonly=on,file=$firmware"
            -drive "if=pflash,unit=1,format=raw,file=$work/uefi-vars.fd"
        )
    fi
    log=$output/$boot_mode.log
    : > "$log"
    if ! timeout 120 qemu-system-x86_64 -machine pc,accel=tcg -m 768 -display none -serial "file:$log" \
        -nic none -no-reboot -boot d -cdrom "$iso" "${options[@]}" ||
        ! grep -Fxq -- "$marker" < <(tr -d '\r' < "$log"); then
        tail -n 100 "$log" >&2
        printf 'Canlı açılış doğrulanamadı: %s (%s)\n' "$boot_mode" "$log" >&2
        exit 1
    fi
    printf 'Canlı açılış doğrulandı: %s\n' "$boot_mode"
done
