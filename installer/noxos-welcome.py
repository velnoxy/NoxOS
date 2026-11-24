#!/usr/bin/env python3
"""
NoxOS İlk Açılış ve Karşılama Sihirbazı (noxos-welcome)
Yeni kullanıcıların sistemi keşfetmesini, güncellemesini ve popüler yazılımları kurmasını sağlar.
"""

import os
import subprocess
import sys


def print_banner():
    print("""
  ======================================================
     👋 NoxOS 1.0 "Caelestia Edition"a Hoş Geldiniz!
  ======================================================
    Dış bağımlılığı en aza indirilmiş, saf Wayland ve 
    Material You odaklı yeni nesil Linux deneyimi.
  ------------------------------------------------------
    """)


def show_menu():
    print(" [1] 🚀 Sistemi Güncelle (dnf5 upgrade)")
    print(" [2] 🎮 Popüler Yazılımları Kur (Flathub)")
    print(" [3] 🎨 Rastgele Duvar Kağıdı ve Renk Seç")
    print(" [4] ⌨️  Klavye Kısayolları Kılavuzu")
    print(" [5] 🖥️  KDE Discover Uygulama Mağazasını Aç")
    print(" [6] ❌ Çıkış")
    print("------------------------------------------------------")


def install_popular_apps():
    print("\n>> Kurulabilir Popüler Yazılımlar:")
    print(" 1) Steam (Oyun Platformu)")
    print(" 2) Discord (İletişim)")
    print(" 3) Spotify (Müzik)")
    print(" 4) Visual Studio Code (Geliştirici Editörü)")
    print(" 5) OBS Studio (Yayın & Kayıt)")
    print(" 6) Hepsini Kur")
    print(" 0) İptal")

    sub = input("\nSeçiminiz: ").strip()
    apps = {
        "1": "com.valvesoftware.Steam",
        "2": "com.discordapp.Discord",
        "3": "com.spotify.Client",
        "4": "com.visualstudio.code",
        "5": "com.obsproject.Studio"
    }

    targets = []
    if sub == "6":
        targets = list(apps.values())
    elif sub in apps:
        targets = [apps[sub]]

    for app in targets:
        print(f">> Kuruluyor: {app}...")
        subprocess.run(["flatpak", "install", "-y", "flathub", app], check=False)


def show_shortcuts():
    print("""
  ======================================================
                NoxOS Temel Kısayolları
  ======================================================
   Super + Enter       : Kitty Terminali Aç
   Super + Space       : Caelestia Uygulama Başlatıcı
   Super + V           : Pano Kopyalama Geçmişi (Cliphist)
   Super + W           : Duvar Kağıdı ve Renkleri Değiştir
   Super + S           : Özel Gizli Çalışma Alanı (Scratchpad)
   Super + E           : Thunar Dosya Yöneticisi
   Super + Q           : Aktif Pencereyi Kapat
   Super + X           : Güç ve Çıkış Menüsü
   Print               : Ekran Görüntüsü ve Çizim Aracı (Swappy)
  ======================================================
    """)
    input("Devam etmek için Enter'a basın...")


def main():
    while True:
        print_banner()
        show_menu()
        choice = input("Lütfen bir seçenek girin [1-6]: ").strip()

        if choice == "1":
            print("\n>> Sistem güncellemeleri kontrol ediliyor...")
            subprocess.run(["sudo", "dnf5", "upgrade", "--refresh"], check=False)
        elif choice == "2":
            install_popular_apps()
        elif choice == "3":
            print("\n>> Duvar kağıdı ve Material 3 renkleri senkronize ediliyor...")
            subprocess.run(["/etc/caelestia/caelestia-env.sh", "random-wallpaper"], check=False)
        elif choice == "4":
            show_shortcuts()
        elif choice == "5":
            subprocess.Popen(["plasma-discover"])
        elif choice == "6":
            print("NoxOS deneyiminizin keyfini çıkarın!")
            sys.exit(0)


if __name__ == "__main__":
    main()
