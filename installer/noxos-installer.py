#!/usr/bin/env python3
"""NoxOS kurulum planının salt okunur terminal önizlemesi."""

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys


USERNAME_PATTERN = re.compile(r"^[a-z_][a-z0-9_-]{0,31}$")
REPO_PRESETS_PATH = Path(__file__).resolve().parents[1] / "configs" / "etc" / "zapret2" / "presets.json"
SYSTEM_PRESETS_PATH = Path("/etc/zapret2/presets.json")


def load_zapret2_presets(presets_file: Path | None = None) -> list[dict]:
    path = presets_file or (REPO_PRESETS_PATH if REPO_PRESETS_PATH.is_file() else SYSTEM_PRESETS_PATH)
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, list) or not data:
        raise ValueError("Zapret2 preset listesi geçersiz.")
    return data


def print_banner():
    print(r"""
  _   _             ___  ____
 | \ | | _____  __ / _ \/ ___|
 |  \| |/ _ \ \/ / | | \___ \
 | |\  | (_) >  <  | |_| |___) |
 |_| \_|\___/_/\_\  \___/|____/
   NoxOS Kurulum Önizlemesi
  (DNF5 + Flatpak + Caelestia M3)
    """)


def choose_desktop_profile() -> str:
    print("\n[Adım 1/5] Masaüstü Deneyimi Seçimi:")
    print("---------------------------------------------------------")
    print(" 1) [Varsayılan] NoxOS Caelestia Edition")
    print("    -> Quickshell / Qt6 QML kabuğu, Hyprland, Matugen renkleri.")
    print()
    print(" 2) NoxOS Plasma Edition")
    print("    -> KDE Plasma 6 masaüstü ortamı, Dolphin, Kate ve Sistem Ayarları.")
    print("---------------------------------------------------------")

    choice = input("Seçiminiz (1 veya 2) [Varsayılan: 1]: ").strip()
    if choice == "2":
        return "plasma"
    return "caelestia"


def is_in_use(device):
    children = device.get("children") or ()
    return any(device.get("mountpoints") or ()) or any(child["type"] != "part" or is_in_use(child) for child in children)


def list_candidate_disks() -> dict[str, dict]:
    result = subprocess.run(
        ["lsblk", "--json", "--paths", "--output", "NAME,TYPE,SIZE,MODEL,SERIAL,RO,MOUNTPOINTS"],
        check=True,
        capture_output=True,
        text=True,
    )
    return {
        disk["name"]: disk
        for disk in json.loads(result.stdout)["blockdevices"]
        if disk["type"] == "disk" and not disk["ro"] and not is_in_use(disk)
    }


def disk_identity(disk: dict) -> tuple[str, str, str]:
    return (
        str(disk.get("size") or ""),
        str(disk.get("model") or ""),
        str(disk.get("serial") or ""),
    )


def get_disk_target() -> dict:
    print("\n[Adım 2/5] Hedef Disk Seçimi:")
    devices = list_candidate_disks()
    if not devices:
        raise ValueError("Bağlı olmayan ve yazılabilir hedef disk bulunamadı.")
    for name, disk in devices.items():
        serial = disk.get("serial") or "-"
        print(f"  {name:<20} {str(disk['size']):<8} {disk.get('model') or '':<20} {serial}")
    target = input("\nÖnizleme için disk aygıtı: ").strip()
    if target not in devices:
        raise ValueError("Listeden uygun bir disk aygıtı seçin.")
    return devices[target]


def get_username() -> str:
    print("\n[Adım 3/5] Kullanıcı Hesabı:")
    username = input("Kullanıcı adı [Varsayılan: nox]: ").strip() or "nox"
    if username == "root" or not USERNAME_PATTERN.fullmatch(username):
        raise ValueError("Geçersiz kullanıcı adı (küçük harf/rakam/-/_ olmalı, root olamaz).")
    return username


def choose_zapret2_preset(presets: list[dict] | None = None) -> dict | None:
    entries = presets if presets is not None else load_zapret2_presets()
    print("\n  Zapret2 DPI Aşım Profili (sistemle birlikte kurulu gelir):")
    print("   0) [Varsayılan] Devre Dışı (kurulu, servis kapalı)")
    for index, preset in enumerate(entries, start=1):
        print(f"  {index:>2}) {preset['label']}")
    choice = input(f"  Zapret2 seçiminiz (0-{len(entries)}) [0]: ").strip() or "0"
    if choice == "0":
        return None
    if not choice.isdigit() or not (1 <= int(choice) <= len(entries)):
        raise ValueError("Geçersiz Zapret2 preset seçimi.")
    return entries[int(choice) - 1]


def configure_features():
    print("\n[Adım 4/5] Ek Özellikler & Donanım Desteği:")
    enable_nvidia = input("NVIDIA Ekran Kartı için özel sürücüler ve Wayland ayarları eklensin mi? (e/h) [h]: ").strip().lower() in ("e", "evet", "y")
    enable_flathub = input("Flathub (Steam, Discord, Spotify desteği) varsayılan aktif edilsin mi? (e/h) [e]: ").strip().lower() not in ("h", "hayir", "n")
    zapret2_preset = choose_zapret2_preset()
    return enable_nvidia, enable_flathub, zapret2_preset


def verify_target_identity(expected_disk: dict) -> bool:
    """Onay öncesi seçilen diskin hâlâ boşta ve aynı donanım kimliğinde olduğunu doğrular."""
    current = list_candidate_disks().get(expected_disk["name"])
    return current is not None and disk_identity(current) == disk_identity(expected_disk)


def run_preview(json_plan: bool = False) -> int:
    print_banner()
    print("Önizleme modu. Diskler yalnızca okunur ve değişiklikler uygulanmaz.")
    desktop = choose_desktop_profile()
    selected_disk = get_disk_target()
    disk = selected_disk["name"]
    username = get_username()
    enable_nvidia, enable_flathub, zapret2_preset = configure_features()
    size, model, serial = disk_identity(selected_disk)

    print("\n[Adım 5/5] Kurulum Özeti:")
    print(f"  * Masaüstü Ortamı : NoxOS {'Caelestia (Hyprland)' if desktop == 'caelestia' else 'KDE Plasma 6'}")
    print(f"  * Hedef Disk      : {disk} ({size}, {model or '-'}, seri: {serial or '-'})")
    print(f"  * Kullanıcı       : {username} (wheel grubu)")
    print("  * Paket Yöneticisi: DNF5 (RPM)")
    print(f"  * Flathub Desteği : {'Aktif' if enable_flathub else 'Pasif'}")
    print(f"  * NVIDIA Ayarları : {'Uygulanacak' if enable_nvidia else 'Standart DRM'}")
    if zapret2_preset is not None:
        print(f"  * Zapret2 Profili : {zapret2_preset['label']} ({zapret2_preset['args']})")
    else:
        print("  * Zapret2 Profili : Kurulu, servis devre dışı")
    print("  * Önyükleyici     : GRUB UEFI (x86_64-efi) + CPU Mikrokod")

    confirm = input("\nPlanı doğrulamak için hedef disk yolunu yeniden yazın: ").strip()
    if confirm != disk:
        print("Önizleme iptal edildi.")
        return 1
    if not verify_target_identity(selected_disk):
        print("Hedef disk durumu veya donanım kimliği değişti; önizleme iptal edildi.", file=sys.stderr)
        return 1

    print("Önizleme planı doğrulandı. Diskte ve kullanıcı hesaplarında değişiklik yapılmadı.")
    if json_plan:
        plan = {
            "mode": "dry-run",
            "desktop": desktop,
            "disk": {"name": disk, "size": size, "model": model, "serial": serial},
            "username": username,
            "groups": ["wheel", "video", "audio", "input", "storage"],
            "nvidia": enable_nvidia,
            "flathub": enable_flathub,
            "zapret2": (
                {
                    "enabled": True,
                    "preset": zapret2_preset["id"],
                    "label": zapret2_preset["label"],
                    "args": zapret2_preset["args"],
                }
                if zapret2_preset is not None
                else {"enabled": False, "preset": "none", "label": "Devre Dışı", "args": ""}
            ),
        }
        print(json.dumps(plan, ensure_ascii=False))
    return 0


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dry-run", action="store_true", help="Kurulum planını önizle (varsayılan).")
    parser.add_argument("--json-plan", action="store_true", help="Doğrulanan önizleme planını JSON olarak yazdır.")
    cli_args = parser.parse_args()
    try:
        sys.exit(run_preview(json_plan=cli_args.json_plan))
    except (EOFError, KeyboardInterrupt):
        sys.exit("Önizleme iptal edildi.")
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError) as error:
        sys.exit(f"Disk ön kontrolü başarısız: {error}")
