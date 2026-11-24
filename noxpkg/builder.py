"""
NoxOS Paket Yöneticisi - Paket İnşa Motoru (nox-build)
Kaynak koddan veya hazır binary dizininden .nox formatında paket üretir.
"""

import io
import json
import os
import tarfile
import time
from pathlib import Path
from typing import Any, Dict, List


def create_nox_package(
    name: str,
    version: str,
    release: int,
    description: str,
    architecture: str,
    dependencies: List[str],
    source_payload_dir: str,
    output_dir: str,
    maintainer: str = "NoxOS Core Team <core@noxos.org>",
    license_type: str = "GPL-3.0-or-later"
) -> str:
    """
    Belirtilen dizindeki dosyaları ve metadata bilgilerini .nox paketine dönüştürür.
    Format:
      - metadata.json: Paket bilgileri, bağımlılıklar, dosya listesi, sağlama toplamları.
      - data.tar: Hedef kök dizine açılacak dosya hiyerarşisi.
    """
    payload_path = Path(source_payload_dir)
    if not payload_path.exists():
        raise FileNotFoundError(f"Paketlenecek dizin bulunamadı: {source_payload_dir}")

    out_path = Path(output_dir)
    out_path.mkdir(parents=True, exist_ok=True)
    pkg_filename = f"{name}-{version}-{release}.{architecture}.nox"
    final_pkg_path = out_path / pkg_filename

    # Dosya listesi çıkarımı
    installed_files = []
    for root, _, files in os.walk(payload_path):
        for file in files:
            full_p = Path(root) / file
            rel_p = str(full_p.relative_to(payload_path)).replace("\\", "/")
            installed_files.append(f"/{rel_p}")

    metadata: Dict[str, Any] = {
        "format_version": "1.0",
        "name": name,
        "version": version,
        "release": release,
        "arch": architecture,
        "description": description,
        "maintainer": maintainer,
        "license": license_type,
        "build_date": int(time.time()),
        "dependencies": dependencies,
        "files": installed_files
    }

    meta_bytes = json.dumps(metadata, indent=2, ensure_ascii=False).encode("utf-8")

    # .nox arşivini oluştur
    with tarfile.open(final_pkg_path, "w") as nox_tar:
        # 1. metadata.json ekle
        meta_info = tarfile.TarInfo(name="metadata.json")
        meta_info.size = len(meta_bytes)
        meta_info.mtime = int(time.time())
        meta_info.mode = 0o644
        nox_tar.addfile(meta_info, io.BytesIO(meta_bytes))

        # 2. data.tar ekle (iç hiyerarşi)
        data_buffer = io.BytesIO()
        with tarfile.open(fileobj=data_buffer, mode="w") as data_tar:
            for item in payload_path.iterdir():
                data_tar.add(str(item), arcname=item.name)

        data_bytes = data_buffer.getvalue()
        data_info = tarfile.TarInfo(name="data.tar")
        data_info.size = len(data_bytes)
        data_info.mtime = int(time.time())
        data_info.mode = 0o644
        nox_tar.addfile(data_info, io.BytesIO(data_bytes))

    print(f">> [nox-build] Paket başarıyla oluşturuldu: {final_pkg_path}")
    return str(final_pkg_path)
