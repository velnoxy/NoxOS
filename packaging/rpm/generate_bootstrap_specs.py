#!/usr/bin/env python3
"""Derleme kökündeki tüm aşama kayıtlarından RPMDB sahiplik paketleri (spec) üretir (Faz 6, F6-06).

Girdi: derleme kökü (ör. /mnt/noxos) altındaki
  sources/.final-system/<aşama>.files  (+ <aşama>.done)   LFS Bölüm 8
  sources/.phase5/files/<aşama>.files  (+ .phase5/<aşama>.done)
  sources/.phase6/files/<aşama>.files  (+ .phase6/<aşama>.done)
  sources/.phase7/files/<aşama>.files  (+ .phase7/<aşama>.done)

Aşamalar gerçek çalışma sırasına (.done değişiklik zamanı) göre dizilir; bir dosyanın sahibi
onu en son kuran aşamadır. Yeniden derleme aşamaları asıl paketin adını alır (ör. systemd-pam ->
systemd), böylece depodan gelen güncellemeler doğru paketi değiştirir.

Üretilen spec'ler dosyaları kurmaz; %install aşamasında kurulu kökten kopyalar ve
`rpm -i --justdb` ile yalnızca veritabanına kaydedilmek üzere paketlenir.
"""

import argparse
import json
import os
from pathlib import Path
import re
import sys

PHASES = (
    # (etiket, durum dizini, .files alt dizini, .done alt dizini)
    ("lfs", "sources/.final-system", "", ""),
    ("phase5", "sources/.phase5", "files", ""),
    ("phase6", "sources/.phase6", "files", ""),
    ("phase7", "sources/.phase7", "files", ""),
)

# Yeniden derleme veya yapılandırma aşamaları -> paket adı.
RENAMES = {
    "shadow-pam": "shadow",
    "systemd-pam": "systemd",
    "glib-gir": "glib",
    "networkmanager-polkit": "networkmanager",
    "pam-config": "noxos-pam-config",
    "libdrm-update": "libdrm",
    "python-markupsafe": "markupsafe",
    "libxkbcommon-update": "libxkbcommon",
    "lua55": "lua",
    "python-pillow": "pillow",
    "python-materialyoucolor": "materialyoucolor",
}

VERSION_OVERRIDES = {
    "ntfs-3g": "2022.10.3",
    "luajit": "2.1^gitb82d612fe6d4",
    "zapret2": "0^git352dc2cafbf1",
    "sqlite": "3.50.4",
}

EXCLUDED_PREFIXES = (
    "/sources/", "/tools/", "/tmp/", "/var/tmp/", "/var/log/", "/var/cache/",
    "/dev/", "/proc/", "/sys/", "/run/", "/var/lib/rpm/", "/usr/lib/sysimage/rpm/",
)
# Sistemin ürettiği/değiştirdiği dosyalar: hiçbir paketin sahibi olmamalı.
EXCLUDED_EXACT = {
    "/etc/ld.so.cache", "/etc/machine-id", "/var/lib/dbus/machine-id",
    "/etc/passwd", "/etc/group", "/etc/shadow", "/etc/gshadow",
    "/etc/passwd-", "/etc/group-", "/etc/shadow-", "/etc/gshadow-",
    "/usr/share/info/dir", "/etc/udev/hwdb.bin", "/usr/lib/udev/hwdb.bin",
    "/usr/lib/locale/locale-archive",
    "/usr/share/glib-2.0/schemas/gschemas.compiled",
    "/usr/lib/gio/modules/giomodule.cache",
    "/usr/lib/gdk-pixbuf-2.0/2.10.0/loaders.cache",
}
EXCLUDED_RE = re.compile(r"^/usr/share/icons/[^/]+/icon-theme\.cache$|^/usr/share/mime/[^/]+$")

ARCHIVE_SUFFIX_RE = re.compile(r"\.(tar\.(xz|gz|bz2|zst)|tgz|tbz2)$")
VERSION_RE = re.compile(r"[-_]?v?([0-9][A-Za-z0-9._+-]*)$")
NAME_VERSION_RE = re.compile(r"^[A-Za-z][A-Za-z0-9+._-]*?[-_]v?([0-9][A-Za-z0-9._+-]*)$")


def parse_version(archive: str) -> str:
    stem = ARCHIVE_SUFFIX_RE.sub("", archive)
    stem = re.sub(r"(-src|-release|\.orig)$", "", stem)
    # Ad, rakamla başlayan ilk "-" / "_" parçasına kadar sürer (dnf5-5.4.9.0 -> 5.4.9.0).
    match = NAME_VERSION_RE.match(stem) or VERSION_RE.search(stem)
    if not match:
        return "0"
    version = match.group(1).lstrip("._-").replace("-", ".")
    version = re.sub(r"[^A-Za-z0-9._+]", ".", version)
    return version or "0"


def should_track(path: str) -> bool:
    if not path.startswith("/") or path in EXCLUDED_EXACT or EXCLUDED_RE.match(path):
        return False
    return not any(path.startswith(prefix) for prefix in EXCLUDED_PREFIXES)


def rpm_files_entry(path: str) -> str:
    """%files satırı. Tırnak içinde rpm glob karakterlerini ([ ] * ?) harf olarak alır (rpm 4.19'da
    denendi; tırnak içindeki ters eğik çizgi ise harf kalır), bu yüzden yalnızca makro işareti kaçırılır.
    /etc altındaki dosyalar yapılandırma sayılır."""
    if '"' in path or "\n" in path:
        raise ValueError(f"Desteklenmeyen dosya adı: {path!r}")
    entry = '"' + path.replace("%", "%%") + '"'
    if path.startswith("/etc/"):
        return f"%config(noreplace) {entry}"
    return entry


def collect_stages(root: Path, versions: dict) -> list:
    """(sıra anahtarı, aşama, paket adı, sürüm, .files yolu) listesi, çalışma sırasına göre."""
    stages = []
    for index, (label, state_rel, files_sub, done_sub) in enumerate(PHASES):
        state = root / state_rel
        if not state.is_dir():
            continue
        files_dir = state / files_sub if files_sub else state
        done_dir = state / done_sub if done_sub else state
        for files_path in sorted(files_dir.glob("*.files")):
            stage = files_path.name[: -len(".files")]
            done = done_dir / f"{stage}.done"
            mtime = done.stat().st_mtime if done.exists() else files_path.stat().st_mtime
            name = RENAMES.get(stage, stage)
            version = versions.get(stage) or versions.get(name) or "0"
            stages.append(((index, mtime), stage, name, version, files_path))
    stages.sort(key=lambda item: item[0])
    return stages


def load_versions(root: Path, manifest: Path | None, lfs_order: Path | None) -> dict:
    versions = {}
    if lfs_order and lfs_order.is_file():
        for line in lfs_order.read_text(encoding="utf-8").splitlines():
            parts = line.split()
            if len(parts) >= 2:
                versions[parts[0]] = parse_version(parts[1])
    if manifest and manifest.is_file():
        packages = json.loads(manifest.read_text(encoding="utf-8")).get("packages", {})
        for name, info in packages.items():
            if info.get("tarball"):
                versions[name] = parse_version(info["tarball"])
    # Arşiv adından çıkarılamayan sürümler (rakamlı ad, git özeti, sayısal kodlama).
    versions.update(VERSION_OVERRIDES)
    # Yeniden derleme aşamaları asıl paketin sürümünü taşır.
    for stage, name in RENAMES.items():
        if name in versions and stage not in versions:
            versions[stage] = versions[name]
    versions.setdefault("noxos-pam-config", "1")
    versions.setdefault("pam-config", "1")
    return versions


def generate(root: Path, output_dir: Path, manifest: Path | None = None, lfs_order: Path | None = None,
             check_exists: bool = True) -> dict:
    output_dir.mkdir(parents=True, exist_ok=True)
    versions = load_versions(root, manifest, lfs_order)
    stages = collect_stages(root, versions)

    owner: dict[str, str] = {}
    pkg_version: dict[str, str] = {}
    pkg_stages: dict[str, list] = {}
    for _, stage, name, version, files_path in stages:
        pkg_version[name] = version  # en son aşamanın sürümü
        pkg_stages.setdefault(name, []).append(stage)
        for raw in files_path.read_text(encoding="utf-8", errors="replace").splitlines():
            path = raw.strip()
            if not should_track(path):
                continue
            if check_exists and not os.path.lexists(str(root) + path):
                continue
            owner[path] = name

    files_by_pkg: dict[str, list] = {}
    for path, name in sorted(owner.items()):
        files_by_pkg.setdefault(name, []).append(path)

    generated = []
    for name in sorted(files_by_pkg):
        owned = files_by_pkg[name]
        version = pkg_version.get(name, "0")
        list_name = f"{name}.list"
        (output_dir / list_name).write_text("\n".join(p.lstrip("/") for p in owned) + "\n", encoding="utf-8")
        files_block = "\n".join(rpm_files_entry(p) for p in owned)
        spec = (
            "%global debug_package %{nil}\n"
            "%global __os_install_post %{nil}\n"
            "%global _build_id_links none\n"
            "%global _binary_payload w3.zstdio\n"
            f"Name:           {name}\n"
            f"Version:        {version}\n"
            "Release:        0.noxos.bootstrap\n"
            f"Summary:        NoxOS base system ownership record ({name})\n"
            "License:        Upstream\n"
            "AutoReq:        no\n"
            "AutoProv:       yes\n\n"
            "%description\n"
            f"Records files installed by the NoxOS build stages {', '.join(pkg_stages[name])} "
            "in the RPM database. Generated by generate_bootstrap_specs.py.\n\n"
            "%install\n"
            'mkdir -p "%{buildroot}"\n'
            f'tar -C "%{{noxos_rootfs}}" --no-recursion -cf - -T "%{{noxos_listdir}}/{list_name}" '
            '| tar -C "%{buildroot}" -xpf -\n\n'
            "%files\n"
            f"{files_block}\n"
        )
        (output_dir / f"{name}.spec").write_text(spec, encoding="utf-8")
        generated.append({"name": name, "version": version, "stages": pkg_stages[name], "files": len(owned)})

    result = {
        "root": str(root),
        "packages": len(generated),
        "tracked_files": len(owner),
        "stages": len(stages),
        "items": generated,
    }
    (output_dir / "manifest.json").write_text(json.dumps(result, indent=2, ensure_ascii=False), encoding="utf-8")
    return result


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--root", type=Path, required=True, help="Derleme kökü (ör. /mnt/noxos)")
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--manifest", type=Path, help="sources/noxos-blfs-manifest.json (sürümler için)")
    parser.add_argument("--lfs-order", type=Path, help="sources/lfs-12.4-systemd/final-system-order.txt")
    args = parser.parse_args(argv)
    result = generate(args.root, args.output_dir, args.manifest, args.lfs_order)
    print(f"{result['packages']} paket, {result['tracked_files']} dosya, {result['stages']} aşama.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
