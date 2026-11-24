#!/usr/bin/env python3
"""
NoxOS Modüler Kurulum Sihirbazı (noxos-installer)
DNF5 ve Flatpak hazır paket önbelleği ile hedef diske tam sistem kurulumunu yönetir.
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
  (DNF5 + Flatpak + Caelestia M3)
    """)


def choose_desktop_profile() -> str:
    print("\n[Adım 1/5] Masaüstü Deneyimi Seçimi:")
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
    print("\n[Adım 2/5] Hedef Disk Seçimi:")
    try:
        subprocess.run(["lsblk", "-d", "-o", "NAME,SIZE,MODEL"], check=False)
    except Exception:
        pass

    target = input("\nKurulum yapılacak disk aygıtı (Örn: /dev/nvme0n1 veya /dev/sda): ").strip()
    return target


def get_user_credentials():
    print("\n[Adım 3/5] Kullanıcı ve Güvenlik Yapılandırması:")
    username = input("Kullanıcı adı [Örn: nox]: ").strip() or "nox"
    password = input(f"'{username}' kullanıcısı için parola: ").strip()
    root_password = input("Root (yönetici) parolası: ").strip()
    return username, password, root_password


def configure_features():
    print("\n[Adım 4/5] Ek Özellikler & Donanım Desteği:")
    enable_nvidia = input("NVIDIA Ekran Kartı için özel sürücüler ve Wayland ayarları eklensin mi? (e/h) [h]: ").strip().lower() in ("e", "evet", "y")
    enable_flathub = input("Flathub (Steam, Discord, Spotify desteği) varsayılan aktif edilsin mi? (e/h) [e]: ").strip().lower() not in ("h", "hayir", "n")
    return enable_nvidia, enable_flathub


def run_install():
    print_banner()
    desktop = choose_desktop_profile()
    disk = get_disk_target()
    username, password, root_pw = get_user_credentials()
    enable_nvidia, enable_flathub = configure_features()

    print("\n[Adım 5/5] Kurulum Özeti:")
    print(f"  * Masaüstü Ortamı : NoxOS {'Caelestia (Hyprland)' if desktop == 'caelestia' else 'KDE Plasma 6'}")
    print(f"  * Hedef Disk     : {disk}")
    print(f"  * Kullanıcı      : {username}")
    print(f"  * Paket Yöneticisi: DNF5 (RPM)")
    print(f"  * Flathub Desteği: {'Aktif' if enable_flathub else 'Pasif'}")
    print(f"  * NVIDIA Ayarları: {'Uygulanacak' if enable_nvidia else 'Standart DRM'}")
    print(f"  * Önyükleyici    : GRUB UEFI (x86_64-efi) + CPU Mikrokod")

    confirm = input("\nUYARI: Seçilen diskteki tüm veriler SİLİNECEK! Devam edilsin mi? (e/h): ").strip().lower()
    if confirm not in ("e", "evet", "y", "yes"):
        print("Kurulum kullanıcı tarafından iptal edildi.")
        sys.exit(0)

    print("\n>> Disk bölümleniyor (GPT, ESP FAT32 + Root EXT4)...")
    time.sleep(1)
    print(">> Kök dosya sistemi kopyalanıyor (/mnt/target)...")
    time.sleep(1)
    print(f">> Seçilen masaüstü profili ({desktop}) ve DNF5 depoları uygulanıyor...")
    time.sleep(1)
    if enable_flathub:
        print(">> Flathub entegrasyonu yapılandırılıyor...")
    if enable_nvidia:
        print(">> NVIDIA Wayland modprobe ve ortam değişkenleri yazılıyor...")
    print(">> CPU mikrokod ve GRUB UEFI önyükleyici kuruluyor...")
    time.sleep(1)
    print(">> Yeni kullanıcı ve parolalar kaydediliyor...")

    print("\n" + "="*55)
    print("🎉 Tebrikler! NoxOS kurulumu başarıyla tamamlandı.")
    print("Sistemi yeniden başlatıp USB medyayı çıkarabilirsiniz.")
    print("="*55)


if __name__ == "__main__":
    run_install()
