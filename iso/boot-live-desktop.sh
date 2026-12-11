#!/bin/bash
# Canlı masaüstü ISO'sunu QEMU'da açar; zaman çizelgesine göre ekran görüntüsü (PNG), tuş ve metin gönderir.
# Kullanım: boot-live-desktop.sh ISO ÇIKTI_DİZİNİ [bios|uefi] [TOPLAM_SANİYE]
# Ortam:
#   NOXOS_TIMELINE  "30:shot,50:key:meta_l-ret,70:type:echo ok,75:key:ret,90:shot" (varsayılan: 30 sn'de bir görüntü)
#   NOXOS_QEMU_ACCEL (kvm yoksa tcg), NOXOS_QEMU_MEM (MB, varsayılan 4096)
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $# -ge 2 ]] || die 'Kullanım: boot-live-desktop.sh ISO ÇIKTI_DİZİNİ [bios|uefi] [TOPLAM_SANİYE]'
iso=$(realpath -e -- "$1")
out=$(realpath -m -- "$2")
mode=${3:-bios}
total=${4:-180}
[[ $mode == bios || $mode == uefi ]] || die 'Kip bios veya uefi olmalı.'
mkdir -p -- "$out"

timeline=${NOXOS_TIMELINE:-}
if [[ -z $timeline ]]; then
    for ((s = 30; s <= total; s += 30)); do timeline+="${timeline:+,}$s:shot"; done
fi

# Istege bagli bos NVMe disk (kurulum denemesi icin): NOXOS_DISK=/yol/disk.raw
disk_opts=()
if [[ -n ${NOXOS_DISK:-} ]]; then
    disk_opts=(-drive "if=none,id=nox0,format=raw,file=$NOXOS_DISK" -device nvme,drive=nox0,serial=noxos0)
fi

# NOXOS_NO_CDROM=1: ISO olmadan yalnizca diskten ac (kurulu sistemi dene).
cd_opts=(-boot d -cdrom "$iso")
[[ ${NOXOS_NO_CDROM:-0} == 1 ]] && cd_opts=(-boot c)

# NOXOS_KERNEL / NOXOS_INITRD / NOXOS_APPEND: GRUB menüsünü atlayıp çekirdeği doğrudan verilen komut satırıyla açar
# (belirli bir GRUB girişini zamanlamaya bağlı tuşlar olmadan denemek için). ISO yine CD-ROM olarak bağlanır.
direct_opts=()
[[ -n ${NOXOS_KERNEL:-} ]] && direct_opts=(-kernel "$NOXOS_KERNEL" -initrd "${NOXOS_INITRD:?NOXOS_INITRD gerekli}" -append "${NOXOS_APPEND:-}")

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
: > "$out/serial2.log"
qemu-system-x86_64 -machine "q35,accel=$accel" -cpu "$cpu" -smp 4 -m "${NOXOS_QEMU_MEM:-4096}" \
    -device virtio-vga -display none -serial "file:$out/serial.log" -serial "file:$out/serial2.log" \
    -qmp "unix:$sock,server,nowait" -nic user,model=virtio-net-pci -usb -device usb-tablet -no-reboot \
    "${cd_opts[@]}" "${opts[@]}" "${disk_opts[@]}" "${direct_opts[@]}" &
qemu=$!
trap 'kill "$qemu" 2>/dev/null || true' EXIT

python3 - "$sock" "$out" "$total" "$timeline" <<'PY'
import json, os, socket, sys, time
sock_path, out, total, timeline = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
s = socket.socket(socket.AF_UNIX)
for _ in range(100):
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
SPECIAL = {" ": "spc", "-": "minus", ".": "dot", "/": "slash", "_": "shift-minus", "=": "equal", ":": "shift-semicolon",
           "\n": "ret", ">": "shift-dot", "<": "shift-comma", "|": "shift-backslash", "'": "apostrophe", "\"": "shift-apostrophe"}

if os.environ.get("NOXOS_KB") == "tr":
    # Canli oturum Turkce-Q: ABD tus kodlarini Turkce duzendeki karakterlere esle.
    SPECIAL.update({"/": "shift-7", "-": "equal", "_": "shift-equal", ".": "slash", "i": "apostrophe", ":": "shift-slash"})

def key(spec):
    call("human-monitor-command", **{"command-line": "sendkey " + spec})

start = time.time()
events = []
for item in timeline.split(","):
    at, kind, *rest = item.split(":", 2)
    events.append((int(at), kind, rest[0] if rest else ""))
for at, kind, arg in sorted(events):
    delay = start + at - time.time()
    if delay > 0:
        time.sleep(delay)
    if kind == "shot":
        target = f"{out}/shot-{at:04d}.png"
        r = call("screendump", filename=target, format="png")
        print(f"{at}s shot -> {target} {'' if 'return' in r else r}", flush=True)
    elif kind == "key":
        key(arg)
        print(f"{at}s key {arg}", flush=True)
    elif kind == "click":
        # click:X:Y  (piksel; ekran 1280x800 varsayilir) sol tik
        px, py = (int(v) for v in arg.split(":"))
        ax, ay = px * 32767 // 1280, py * 32767 // 800
        call("input-send-event", events=[{"type": "abs", "data": {"axis": "x", "value": ax}},
                                         {"type": "abs", "data": {"axis": "y", "value": ay}}])
        time.sleep(0.5)
        call("input-send-event", events=[{"type": "btn", "data": {"down": True, "button": "left"}}])
        time.sleep(0.3)
        call("input-send-event", events=[{"type": "btn", "data": {"down": False, "button": "left"}}])
        print(f"{at}s click {arg}", flush=True)
    elif kind == "type":
        for ch in arg:
            key(SPECIAL.get(ch, ch))
            time.sleep(float(os.environ.get("NOXOS_TYPE_DELAY", "0.08")))
        print(f"{at}s type {arg!r}", flush=True)
rest = start + total - time.time()
if rest > 0:
    time.sleep(rest)
PY
kill "$qemu" 2>/dev/null || true
wait "$qemu" 2>/dev/null || true
printf 'Seri günlük: %s (%s satır)\n' "$out/serial.log" "$(wc -l < "$out/serial.log")"
