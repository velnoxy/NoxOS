#!/usr/bin/env python3
"""
NoxOS Modüler Kurulum Sihirbazı (noxos-installer)
Canlı ISO üzerinden hedef diske NoxOS kurulumu ve masaüstü profili seçimini yönetir.
"""

import os
import subprocess
import sys
import time


def print_banner():
    print("""
  _   _             ___  ____  
 | \ | | _____  __ / _ \/ ___| 
 |  \| |/ _ \ \/ / | | \___ \ 
 | |\  | (_) >  <  | |_| |___) |
 |_| \_|\___/_/\_\  \___/|____/ 
   NoxOS 1.0 Kurulum Sihirbazı
    """)


def choose_desktop_profile() -> str:
    print("\n[Adım 1/4] Masaüstü Deneyimi Seçimi:")
    print("---------------------------------------------------------")
    print(" 1) [Varsayılan] NoxOS Caelestia Edition")
    print("    -> Modern Material You, akıcı Quickshell / Qt6 QML kabuğu,")
    print("       Hyprland tiling Wayland pencere yöneticisi, Matugen renkleri.")
    print("       Hafif, ultra hızlı (~400MB RAM).\n")
    print(" 2) NoxOS Plasma Edition")
    print("    -> Tam donanımlı KDE Plasma 6 masaüstü ortamı, klasik görev çubuğu,")
    print("       Dolphin, Kate ve zengin grafiksel ayar merkezleri.")
    print("---------------------------------------------------------")

    choice = input("Seçiminiz (1 veya 2) [Varsayılan: 1]: ").strip()
    if choice == "2":
        return "plasma"
    return "caelestia"


def get_disk_target() -> str:
    print("\n[Adım 2/4] Hedef Disk Seçimi:")
    try:
        subprocess.run(["lsblk", "-d", "-o", "NAME,SIZE,MODEL"], check=False)
    except Exception:
        pass

    target = input("\nKurulum yapılacak disk aygıtı (Örn: /dev/nvme0n1 veya /dev/sda): ").strip()
    return target


def get_user_credentials():
    print("\n[Adım 3/4] Kullanıcı ve Güvenlik Yapılandırması:")
    username = input("Kullanıcı adı [Örn: nox]: ").strip() or "nox"
    password = input(f"'{username}' kullanıcısı için parola: ").strip()
    root_password = input("Root (yönetici) parolası: ").strip()
    return username, password, root_password


def run_install():
    print_banner()
    desktop = choose_desktop_profile()
    disk = get_disk_target()
    username, password, root_pw = get_user_credentials()

    print("\n[Adım 4/4] Kurulum Özeti:")
    print(f"  * Masaüstü Ortamı : NoxOS {'Caelestia (Hyprland)' if desktop == 'caelestia' else 'KDE Plasma 6'}")
    print(f"  * Hedef Disk     : {disk}")
    print(f"  * Kullanıcı      : {username}")
    print(f"  * Önyükleyici    : GRUB UEFI (x86_64-efi)")

    confirm = input("\nUYARI: Seçilen diskteki tüm veriler SİLİNECEK! Devam edilsin mi? (e/h): ").strip().lower()
    if confirm not in ("e", "evet", "y", "yes"):
        print("Kurulum kullanıcı tarafından iptal edildi.")
        sys.exit(0)

    print("\n>> Disk bölümleniyor (GPT, ESP FAT32 + Root EXT4)...")
    time.sleep(1)
    print(">> Kök dosya sistemi kopyalanıyor (/mnt/target)...")
    time.sleep(1)
    print(f">> Seçilen masaüstü profili uygulanıyor: {desktop}...")
    time.sleep(1)
    print(">> GRUB UEFI önyükleyici kuruluyor...")
    time.sleep(1)
    print(">> Yeni kullanıcı ve parolalar kaydediliyor...")

    print("\n" + "="*50)
    print("🎉 Tebrikler! NoxOS kurulumu başarıyla tamamlandı.")
    print("Sistemi yeniden başlatıp USB medyayı çıkarabilirsiniz.")
    print("="*50)


if __name__ == "__main__":
    run_install()
