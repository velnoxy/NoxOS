"""
NoxOS Paket Yöneticisi - Kurulum ve Kaldırma Kancaları (Hooks)
"""

import shutil
import subprocess
import sys
from typing import List


def run_command(cmd: List[str], check: bool = False) -> bool:
    """Komutu güvenli biçimde çalıştırır."""
    try:
        res = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        return res.returncode == 0
    except FileNotFoundError:
        return False
    except Exception as e:
        print(f"[noxpkg-hook] Uyarı: {cmd[0]} çalıştırılırken hata: {e}", file=sys.stderr)
        return False


def run_post_install_hooks(root_dir: str = "/") -> None:
    """
    Paket kurulumundan sonra sistem çapında tetiklenmesi gereken
    kütüphane, menü, font ve şema güncellemelerini çalıştırır.
    """
    print(">> [Hook] Sistem önbellekleri ve bağlayıcılar güncelleniyor...")

    # 1. Dinamik Kütüphane Bağlayıcısı (ldconfig)
    if shutil.which("ldconfig"):
        run_command(["ldconfig", "-r", root_dir] if root_dir != "/" else ["ldconfig"])

    # 2. Masaüstü Menü Kısayolları (update-desktop-database)
    if shutil.which("update-desktop-database"):
        run_command(["update-desktop-database", "-q"])

    # 3. MIME Türleri Veritabanı (update-mime-database)
    if shutil.which("update-mime-database"):
        mime_dir = f"{root_dir}/usr/share/mime" if root_dir != "/" else "/usr/share/mime"
        run_command(["update-mime-database", mime_dir])

    # 4. GLib Ayar Şemaları (glib-compile-schemas)
    if shutil.which("glib-compile-schemas"):
        schema_dir = f"{root_dir}/usr/share/glib-2.0/schemas" if root_dir != "/" else "/usr/share/glib-2.0/schemas"
        run_command(["glib-compile-schemas", schema_dir])

    # 5. Font Önbelleği (fc-cache)
    if shutil.which("fc-cache"):
        run_command(["fc-cache", "-s"])
