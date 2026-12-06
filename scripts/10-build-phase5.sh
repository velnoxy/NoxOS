#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 1 && $1 == /* ]] ||
    die 'Kullanım: 10-build-phase5.sh /derleme-kökü'
root=$(realpath -e -- "$1")
[[ $root != / && -f $root/.noxos-build-root && -f $root/sources/.final-system/verified ]] ||
    die 'Doğrulanmış Faz 4 derleme kökü gerekli.'

scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
manifest=$scripts/../sources/noxos-blfs-manifest.json
blfs_dir=$root/sources/blfs
[[ -f $manifest && -d $blfs_dir ]] || die 'BLFS manifesti veya sources/blfs dizini eksik.'

python3 -B - "$manifest" "$blfs_dir" <<'PY'
import hashlib, json, sys
from pathlib import Path

manifest = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))["packages"]
blfs_dir = Path(sys.argv[2])
order = [
    "sudo",
    "libmnl",
    "libnfnetlink",
    "libnftnl",
    "jansson",
    "nftables",
    "libnetfilter_queue",
    "luajit",
    "zapret2",
    "dosfstools",
    "exfatprogs",
    "ntfs-3g",
    "pcre2",
    "glib",
    "ell",
    "iwd",
    "libndp",
    "curl",
    "libxml2",
    "libxslt",
    "networkmanager",
    "alsa-lib",
    "libsndfile",
    "lua",
    "pipewire",
    "wireplumber",
    "cmake",
    "json-c",
    "popt",
    "libaio",
    "lvm2",
    "cryptsetup",
    "libpng",
    "libdrm",
    "freetype",
    "libevdev",
    "xkeyboard-config",
    "libxkbcommon",
    "plymouth",
    "efivar",
    "efibootmgr",
    "shim",
    "git",
    "ca-certificates",
    "bluez",
    "brightnessctl",
    "linux-pam",
    "duktape",
    "polkit",
    "libgudev",
    "libatasmart",
    "libbytesize",
    "keyutils",
    "libnvme",
    "libblockdev",
    "udisks2",
    "upower",
    "power-profiles-daemon",
    "gobject-introspection",
    "pygobject",
    "dbus-python",
    "firewalld",
    "linux-firmware",
    "wireless-regdb",
    "intel-ucode",
]
for pkg in order:
    info = manifest[pkg]
    tarball = blfs_dir / info["tarball"]
    if not tarball.is_file():
        raise SystemExit(f"[HATA] Kaynak arşivi eksik: {tarball}")
    actual = hashlib.sha256(tarball.read_bytes()).hexdigest()
    if actual != info["sha256"]:
        raise SystemExit(f"[HATA] SHA-256 uyuşmuyor ({pkg}): {actual} != {info['sha256']}")
print(f"Faz 5 çekirdek paket kaynakları doğrulandı ({len(order)} arşiv).")
PY

install -m 0755 "$scripts/build-phase5-chroot.sh" "$root/sources/.build-phase5.sh"
exec bash "$scripts/04-enter-chroot.sh" "$root" /bin/bash /sources/.build-phase5.sh
