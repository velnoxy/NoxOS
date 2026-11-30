import argparse
import hashlib
import json
import re
from pathlib import Path
from urllib.parse import urlsplit


MANIFEST = Path(__file__).resolve().parents[1] / "sources" / "lfs-12.4-systemd"
DESKTOP_MANIFEST = Path(__file__).resolve().parents[1] / "sources" / "noxos-desktop-manifest.json"
BLFS_MANIFEST = Path(__file__).resolve().parents[1] / "sources" / "noxos-blfs-manifest.json"


def rows(filename):
    return (line.split() for line in (MANIFEST / filename).read_text(encoding="utf-8").splitlines() if line.strip())


def read_sums(filename, length):
    sums = {}
    for digest, name in rows(filename):
        if name in sums or not re.fullmatch(rf"[0-9a-f]{{{length}}}", digest):
            raise ValueError(f"{filename}: geçersiz veya yinelenen kayıt: {name}")
        sums[name] = digest
    return sums


def verify(directory, toolchain_only):
    urls = {}
    for (url,) in rows("wget-list"):
        parsed = urlsplit(url)
        name = parsed.path.rsplit("/", 1)[-1]
        if parsed.scheme != "https" or not parsed.netloc or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.+-]*", name) or name in urls:
            raise ValueError(f"Geçersiz veya yinelenen kaynak: {url}")
        urls[name] = url

    md5 = read_sums("md5sums", 32)
    sha256 = read_sums("toolchain.sha256", 64)
    toolchain = {name for _, *names in rows("toolchain-order.txt") for name in names}
    if not urls or urls.keys() != md5.keys() or not toolchain or toolchain != sha256.keys() or not toolchain <= urls.keys():
        raise ValueError("Kaynak listesi, sağlama toplamları ve çapraz derleme sırası uyuşmuyor.")
    temporary_stages = set()
    for stage, archive, executable, *dependencies in rows("temporary-tools-order.txt"):
        if stage in temporary_stages or not re.fullmatch(r"[a-z0-9-]+", stage):
            raise ValueError(f"Geçersiz veya yinelenen geçici araç aşaması: {stage}")
        if not re.fullmatch(r"[a-z0-9+-]+", executable) or not {archive, *dependencies} <= urls.keys():
            raise ValueError(f"Geçici araç aşamasının kaynağı veya çalıştırılabilir dosyası geçersiz: {stage}")
        temporary_stages.add(stage)
    if not temporary_stages:
        raise ValueError("Geçici araç derleme sırası boş.")
    final_stages = set()
    for stage, archive, *dependencies in rows("final-system-order.txt"):
        if stage in final_stages or not re.fullmatch(r"[a-z0-9-]+", stage):
            raise ValueError(f"Geçersiz veya yinelenen temel sistem aşaması: {stage}")
        if not {archive, *dependencies} <= urls.keys():
            raise ValueError(f"Temel sistem aşamasının kaynağı geçersiz: {stage}")
        final_stages.add(stage)
    if not final_stages:
        raise ValueError("Temel sistem derleme sırası boş.")

    names = sorted(toolchain if toolchain_only else urls)
    if directory is not None:
        failures = []
        for name in names:
            try:
                with (directory / name).open("rb") as source:
                    if name in sha256:
                        actual = hashlib.file_digest(source, "sha256").hexdigest()
                        expected = sha256[name]
                    else:
                        actual = hashlib.file_digest(source, lambda: hashlib.md5(usedforsecurity=False)).hexdigest()
                        expected = md5[name]
            except OSError as error:
                failures.append(f"{name}: {error.strerror}")
                continue
            if actual != expected:
                failures.append(f"{name}: sağlama toplamı uyuşmuyor")
        if failures:
            raise ValueError("\n".join(failures))
        print(f"{len(names)} kaynak dosyası doğrulandı.")
    else:
        desktop = json.loads(DESKTOP_MANIFEST.read_text(encoding="utf-8"))
        required_profiles = {"common", "caelestia", "plasma", "live", "nvidia", "fonts"}
        if not required_profiles <= set(desktop.get("profiles", {})):
            raise ValueError("Masaüstü paket manifestinde zorunlu profiller eksik.")
        for profile_name, packages in desktop["profiles"].items():
            if not packages or len(packages) != len(set(packages)):
                raise ValueError(f"Masaüstü profili boş veya yinelenen paket içeriyor: {profile_name}")
        blfs = json.loads(BLFS_MANIFEST.read_text(encoding="utf-8"))
        graph = blfs.get("packages", {})
        all_desktop = {pkg for packages in desktop["profiles"].values() for pkg in packages}
        missing_graph = sorted(all_desktop - set(graph))
        if missing_graph:
            raise ValueError(f"BLFS manifestinde eksik paketler var: {', '.join(missing_graph)}")
        for pkg, info in graph.items():
            if not isinstance(info.get("phase"), int) or not info.get("upstream", "").startswith("http"):
                raise ValueError(f"Geçersiz BLFS paket meta verisi: {pkg}")
            unknown_deps = [dep for dep in info.get("deps", []) if dep not in graph]
            if unknown_deps:
                raise ValueError(f"{pkg} bilinmeyen bağımlılık içeriyor: {unknown_deps}")
        print(
            f"LFS 12.4-systemd manifesti doğrulandı ({len(urls)} kaynak, {len(toolchain)} SHA-256), "
            f"{len(desktop['profiles'])} profil ve {len(graph)} BLFS/faz paketi eşlendi."
        )


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="NoxOS LFS 12.4-systemd kaynaklarını doğrula.")
    parser.add_argument("--verify-dir", type=Path)
    parser.add_argument("--toolchain-only", action="store_true")
    args = parser.parse_args()
    try:
        verify(args.verify_dir, args.toolchain_only)
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")
