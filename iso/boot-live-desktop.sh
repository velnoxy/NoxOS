#!/bin/bash
# Canlı masaüstü ISO'sunu QEMU'da açar, belirli aralıklarla ekran görüntüsü (PNG) ve seri günlük kaydeder.
# Kullanım: boot-live-desktop.sh ISO ÇIKTI_DİZİNİ [bios|uefi] [SANİYE] [AralıkSn]
# Ortam: NOXOS_QEMU_ACCEL (varsayılan kvm yoksa tcg), NOXOS_QEMU_MEM (MB, varsayılan 4096)
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $# -ge 2 ]] || die 'Kullanım: boot-live-desktop.sh ISO ÇIKTI_DİZİNİ [bios|uefi] [SANİYE] [ARALIK]'
iso=$(realpath -e -- "$1")
out=$(realpath -m -- "$2")
mode=${3:-bios}
total=${4:-180}
every=${5:-30}
[[ $mode == bios || $mode == uefi ]] || die 'Kip bios veya uefi olmalı.'
mkdir -p -- "$out"

accel=${NOXOS_QEMU_ACCEL:-}
if [[ -z $accel ]]; then
    [[ -w /dev/kvm ]] && accel=kvm || accel=tcg
fi
cpu=qemu64
[[ $accel == kvm ]] && cpu=host

opts=()
if [[ $mode == uefi ]]; then
    work=$(mktemp -d)
    trap 'rm -rf -- "$work"' EXIT
    cp -- "${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}" "$work/vars.fd"
    opts=(-drive "if=pflash,unit=0,format=raw,readonly=on,file=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}"
          -drive "if=pflash,unit=1,format=raw,file=$work/vars.fd")
fi

sock=$out/qmp.sock
rm -f -- "$sock" "$out"/shot-*.png
: > "$out/serial.log"
qemu-system-x86_64 -machine "q35,accel=$accel" -cpu "$cpu" -smp 4 -m "${NOXOS_QEMU_MEM:-4096}" \
    -device virtio-vga -display none -serial "file:$out/serial.log" -serial "file:$out/serial2.log" \
    -qmp "unix:$sock,server,nowait" -nic user,model=virtio-net-pci -no-reboot \
    -boot d -cdrom "$iso" "${opts[@]}" &
qemu=$!
trap 'kill "$qemu" 2>/dev/null || true' EXIT

shot() {
    python3 - "$sock" "$1" <<'PY'
import json, socket, sys, time
sock_path, target = sys.argv[1:3]
s = socket.socket(socket.AF_UNIX)
for _ in range(50):
    try:
        s.connect(sock_path)
        break
    except OSError:
        time.sleep(0.2)
f = s.makefile("rw")
f.readline()
def call(cmd, **args):
    f.write(json.dumps({"execute": cmd, "arguments": args}) + "\n")
    f.flush()
    while True:
        line = json.loads(f.readline())
        if "return" in line or "error" in line:
            return line
call("qmp_capabilities")
print(call("screendump", filename=target, format="png"))
PY
}

elapsed=0
while (( elapsed < total )) && kill -0 "$qemu" 2>/dev/null; do
    sleep "$every"
    elapsed=$((elapsed + every))
    shot "$out/shot-$(printf '%04d' "$elapsed").png" >/dev/null 2>&1 || true
    printf '%ss: %s\n' "$elapsed" "$(ls "$out"/shot-*.png 2>/dev/null | tail -1)"
done
kill "$qemu" 2>/dev/null || true
wait "$qemu" 2>/dev/null || true
printf 'Seri günlük: %s (%s satır)\n' "$out/serial.log" "$(wc -l < "$out/serial.log")"
