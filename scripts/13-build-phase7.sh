#!/bin/bash
# Faz 7 (grafik yığını ve masaüstü) paketlerini chroot içinde derler.
# Kaynaklar: manifestte arşivi (tarball) tanımlı tüm Faz 7 paketleri SHA-256 ile doğrulanır.
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 1 && $1 == /* ]] ||
    die 'Kullanım: 13-build-phase7.sh /derleme-kökü'
root=$(realpath -e -- "$1")
[[ $root != / && -f $root/.noxos-build-root && -f $root/sources/.phase5/verified && -f $root/sources/.phase6/verified ]] ||
    die 'Doğrulanmış Faz 5 ve Faz 6 derleme kökü gerekli.'

scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
manifest=$scripts/../sources/noxos-blfs-manifest.json
blfs_dir=$root/sources/blfs
[[ -f $manifest && -d $blfs_dir ]] || die 'BLFS manifesti veya sources/blfs dizini eksik.'

python3 -B - "$manifest" "$blfs_dir" <<'PY'
import hashlib, json, sys
from pathlib import Path

manifest = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))["packages"]
blfs_dir = Path(sys.argv[2])
checked = set()
for pkg, info in manifest.items():
    if info.get("phase") != 7 or "tarball" not in info or info["tarball"] in checked:
        continue
    tarball = blfs_dir / info["tarball"]
    if not tarball.is_file():
        raise SystemExit(f"[HATA] Kaynak arşivi eksik ({pkg}): {tarball}")
    actual = hashlib.sha256(tarball.read_bytes()).hexdigest()
    if actual != info["sha256"]:
        raise SystemExit(f"[HATA] SHA-256 uyuşmuyor ({pkg}): {actual} != {info['sha256']}")
    checked.add(info["tarball"])
print(f"Faz 7 paket kaynakları doğrulandı ({len(checked)} arşiv).")
PY

install -m 0755 "$scripts/build-phase7-chroot.sh" "$root/sources/.build-phase7.sh"
exec bash "$scripts/04-enter-chroot.sh" "$root" /bin/bash /sources/.build-phase7.sh
