#!/usr/bin/env python3
"""
NoxOS Paket Yöneticisi (noxpkg)
Minimalist, hızlı ve kanca destekli bağımsız paket yönetim motoru.
"""

import argparse
import io
import json
import os
import shutil
import sys
import tarfile
from pathlib import Path
from typing import Any, Dict, List

from hooks import run_post_install_hooks


DEFAULT_DB_DIR = "/var/lib/noxpkg"


class NoxDatabase:
    """Kurulu paketlerin ve dosyaların kaydını tutan yerel veritabanı."""

    def __init__(self, db_dir: str):
        self.db_dir = Path(db_dir)
        self.db_file = self.db_dir / "installed.json"
        self._ensure_db()

    def _ensure_db(self) -> None:
        if not self.db_dir.exists():
            try:
                self.db_dir.mkdir(parents=True, exist_ok=True)
            except PermissionError:
                # Root değilse fallback olarak yerel dizini kullan
                self.db_dir = Path.home() / ".local/share/noxpkg"
                self.db_dir.mkdir(parents=True, exist_ok=True)
                self.db_file = self.db_dir / "installed.json"

        if not self.db_file.exists():
            self._save({})

    def _load(self) -> Dict[str, Any]:
        try:
            with open(self.db_file, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            return {}

    def _save(self, data: Dict[str, Any]) -> None:
        with open(self.db_file, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)

    def is_installed(self, name: str) -> bool:
        return name in self._load()

    def get_package(self, name: str) -> Any:
        return self._load().get(name)

    def list_packages(self) -> List[Dict[str, Any]]:
        return list(self._load().values())

    def register(self, metadata: Dict[str, Any]) -> None:
        db = self._load()
        db[metadata["name"]] = metadata
        self._save(db)

    def unregister(self, name: str) -> None:
        db = self._load()
        if name in db:
            del db[name]
            self._save(db)


class NoxPkgManager:
    """Paket kurulum, kaldırma ve sorgulama işlemlerini yürüten ana sınıf."""

    def __init__(self, root_dir: str = "/", db_dir: str = DEFAULT_DB_DIR):
        self.root_dir = Path(root_dir)
        self.db = NoxDatabase(db_dir)

    def install(self, package_path: str) -> bool:
        pkg_p = Path(package_path)
        if not pkg_p.exists():
            print(f"[HATA] Paket dosyası bulunamadı: {package_path}", file=sys.stderr)
            return False

        print(f">> [noxpkg] Paket açılıyor: {pkg_p.name}...")
        try:
            with tarfile.open(pkg_p, "r") as nox_tar:
                # 1. metadata.json oku
                meta_file = nox_tar.extractfile("metadata.json")
                if not meta_file:
                    print("[HATA] Geçersiz paket: metadata.json eksik!", file=sys.stderr)
                    return False
                metadata = json.loads(meta_file.read().decode("utf-8"))

                pkg_name = metadata["name"]
                pkg_version = metadata["version"]

                if self.db.is_installed(pkg_name):
                    print(f">> [Bilgi] {pkg_name} zaten kurulu. Güncelleniyor...")

                # 2. data.tar çıkar ve kök dizine uygula
                data_tar_file = nox_tar.extractfile("data.tar")
                if not data_tar_file:
                    print("[HATA] Geçersiz paket: data.tar eksik!", file=sys.stderr)
                    return False

                with tarfile.open(fileobj=data_tar_file, mode="r") as data_tar:
                    data_tar.extractall(path=self.root_dir)

                # 3. Veritabanına kaydet
                self.db.register(metadata)
                print(f">> [noxpkg] {pkg_name} ({pkg_version}) başarıyla kuruldu.")

                # 4. Kancaları (hooks) çalıştır
                run_post_install_hooks(str(self.root_dir))
                return True

        except Exception as e:
            print(f"[HATA] Kurulum sırasında hata oluştu: {e}", file=sys.stderr)
            return False

    def remove(self, name: str) -> bool:
        if not self.db.is_installed(name):
            print(f"[HATA] '{name}' adında kurulu bir paket bulunamadı.", file=sys.stderr)
            return False

        metadata = self.db.get_package(name)
        files = metadata.get("files", [])
        print(f">> [noxpkg] {name} kaldırılıyor ({len(files)} dosya)...")

        # Dosyaları sil
        for rel_file in files:
            target_path = self.root_dir / rel_file.lstrip("/")
            if target_path.exists() and not target_path.is_dir():
                try:
                    target_path.unlink()
                except Exception as e:
                    print(f"  [Uyarı] Dosya silinemedi: {target_path} ({e})")

        # Veritabanından temizle
        self.db.unregister(name)
        print(f">> [noxpkg] {name} başarıyla kaldırıldı.")

        # Kancaları çalıştır
        run_post_install_hooks(str(self.root_dir))
        return True

    def list_installed(self) -> None:
        pkgs = self.db.list_packages()
        if not pkgs:
            print("Sistemde kurulu NoxOS paketi bulunmuyor.")
            return

        print(f"{'PAKET ADI':<24} {'SÜRÜM':<16} {'AÇIKLAMA'}")
        print("-" * 70)
        for p in pkgs:
            print(f"{p['name']:<24} {p['version']:<16} {p.get('description', '')}")

    def info(self, name: str) -> None:
        pkg = self.db.get_package(name)
        if not pkg:
            print(f"Paket bulunamadı: {name}")
            return

        print(f"Adı         : {pkg['name']}")
        print(f"Sürüm       : {pkg['version']}-{pkg.get('release', 1)}")
        print(f"Mimari      : {pkg.get('arch', 'x86_64')}")
        print(f"Lisans      : {pkg.get('license', 'Bilinmiyor')}")
        print(f"Geliştirici : {pkg.get('maintainer', 'Bilinmiyor')}")
        print(f"Açıklama    : {pkg.get('description', '')}")
        print(f"Bağımlılık  : {', '.join(pkg.get('dependencies', [])) or 'Yok'}")
        print(f"Dosya Sayısı: {len(pkg.get('files', []))}")


def main():
    parser = argparse.ArgumentParser(description="NoxOS Paket Yöneticisi")
    subparsers = parser.add_subparsers(dest="command")

    # install
    install_cmd = subparsers.add_parser("install", help="Bir .nox paketini kurar")
    install_cmd.add_argument("package", help="Kurulacak .nox dosya yolu")
    install_cmd.add_argument("--root", default="/", help="Hedef kök dizin")

    # remove
    remove_cmd = subparsers.add_parser("remove", help="Kurulu bir paketi kaldırır")
    remove_cmd.add_argument("name", help="Kaldırılacak paket adı")
    remove_cmd.add_argument("--root", default="/", help="Hedef kök dizin")

    # list
    subparsers.add_parser("list", help="Kurulu paketleri listeler")

    # info
    info_cmd = subparsers.add_parser("info", help="Paket detaylarını gösterir")
    info_cmd.add_argument("name", help="Sorgulanacak paket adı")

    args = parser.parse_args()
    if not args.command:
        parser.print_help()
        sys.exit(1)

    mgr = NoxPkgManager(root_dir=getattr(args, "root", "/"))

    if args.command == "install":
        success = mgr.install(args.package)
        sys.exit(0 if success else 1)
    elif args.command == "remove":
        success = mgr.remove(args.name)
        sys.exit(0 if success else 1)
    elif args.command == "list":
        mgr.list_installed()
    elif args.command == "info":
        mgr.info(args.name)


if __name__ == "__main__":
    main()
