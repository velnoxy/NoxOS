#!/usr/bin/env python3
"""NoxOS ilk açılış ve karşılama sihirbazı (noxos-welcome)."""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys


POPULAR_APPS = {
    "1": ("Steam", "com.valvesoftware.Steam"),
    "2": ("Discord", "com.discordapp.Discord"),
    "3": ("Spotify", "com.spotify.Client"),
    "4": ("Visual Studio Code", "com.visualstudio.code"),
    "5": ("OBS Studio", "com.obsproject.Studio"),
}

CAELESTIA_ENV_SCRIPT = Path("/etc/caelestia/caelestia-env.sh")


def detect_profile(requested: str = "auto") -> str:
    """Aktif masaüstü profilini döndürür: 'caelestia' veya 'plasma'."""
    if requested in ("caelestia", "plasma"):
        return requested
    desktop = f"{os.environ.get('XDG_CURRENT_DESKTOP', '')}:{os.environ.get('XDG_SESSION_DESKTOP', '')}".lower()
    if "kde" in desktop or "plasma" in desktop:
        return "plasma"
    return "caelestia"


def get_welcome_marker(state_home: Path | None = None) -> Path:
    """İlk açılış tamamlama işaret dosyasının yolunu döndürür."""
    base = state_home or Path(os.environ.get("XDG_STATE_HOME") or (Path.home() / ".local" / "state"))
    return base / "noxos" / "welcome.done"


def mark_welcome_done(marker: Path) -> bool:
    """Başlangıçta tekrar gösterme tercihini kaydeder."""
    try:
        marker.parent.mkdir(parents=True, exist_ok=True)
        marker.write_text("dismissed\n", encoding="utf-8")
        return True
    except OSError as error:
        print(f"[HATA] Durum dosyası yazılamadı ({marker}): {error}", file=sys.stderr)
        return False


def print_banner(profile: str) -> None:
    edition = "Plasma Edition" if profile == "plasma" else "Caelestia Edition"
    subtitle = (
        "KDE Plasma 6, Wayland ve DNF5 tabanlı masaüstü deneyimi."
        if profile == "plasma"
        else "Wayland native Hyprland, Caelestia Shell ve DNF5 deneyimi."
    )
    print(f"""
  ======================================================
     NoxOS "{edition}" Karşılama Sihirbazı
  ======================================================
    {subtitle}
  ------------------------------------------------------
    """)


def show_menu(profile: str) -> None:
    print(" [1] Sistemi Güncelle (dnf5 upgrade)")
    print(" [2] Popüler Yazılımları Kur (Flathub)")
    if profile == "caelestia":
        print(" [3] Rastgele Duvar Kağıdı ve Renk Seç")
    else:
        print(" [3] Duvar Kağıdı Bilgisi (KDE Sistem Ayarları)")
    print(" [4] Klavye Kısayolları Kılavuzu")
    print(" [5] KDE Discover Uygulama Mağazasını Aç")
    print(" [6] Zapret2 DPI Aşım Profili Seç / Değiştir")
    print(" [7] Başlangıçta Tekrar Gösterme")
    print(" [8] Çıkış")
    print("------------------------------------------------------")


def run_system_upgrade() -> int:
    """Yetki yükseltme aracı ve dnf5 mevcutsa sistem güncellemesini çalıştırır."""
    if shutil.which("dnf5") is None:
        print("[HATA] dnf5 komutu bulunamadı.", file=sys.stderr)
        return 127
    if os.geteuid() == 0:
        cmd = ["dnf5", "upgrade", "--refresh"]
    elif shutil.which("pkexec") is not None:
        cmd = ["pkexec", "dnf5", "upgrade", "--refresh"]
    elif shutil.which("sudo") is not None:
        cmd = ["sudo", "dnf5", "upgrade", "--refresh"]
    else:
        print("[HATA] Yetki yükseltme aracı (pkexec veya sudo) bulunamadı.", file=sys.stderr)
        return 127

    print("\n>> Sistem güncellemeleri kontrol ediliyor...")
    try:
        result = subprocess.run(cmd, check=False)
    except OSError as error:
        print(f"[HATA] Güncelleme başlatılamadı: {error}", file=sys.stderr)
        return 1
    if result.returncode != 0:
        print(f"[UYARI] Güncelleme komutu başarısız oldu (çıkış: {result.returncode}).", file=sys.stderr)
    return result.returncode


def check_flathub_ready() -> bool:
    """Flatpak kurulu mu ve flathub deposu ekli mi kontrol eder."""
    if shutil.which("flatpak") is None:
        print("[HATA] flatpak komutu bulunamadı.", file=sys.stderr)
        return False
    try:
        remotes = subprocess.run(
            ["flatpak", "remotes", "--columns=name"],
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError as error:
        print(f"[HATA] Flatpak depoları okunamadı: {error}", file=sys.stderr)
        return False
    if remotes.returncode != 0 or "flathub" not in remotes.stdout.split():
        print("[HATA] Flathub deposu yapılandırılmamış veya erişilemiyor.", file=sys.stderr)
        return False
    return True


def install_popular_apps() -> int:
    print("\n>> Kurulabilir Popüler Yazılımlar:")
    for key, (label, app_id) in POPULAR_APPS.items():
        print(f" {key}) {label} ({app_id})")
    print(" 6) Hepsini Kur")
    print(" 0) İptal")

    sub = input("\nSeçiminiz: ").strip()
    if sub == "0" or not sub:
        return 0
    if sub == "6":
        targets = [app_id for _, app_id in POPULAR_APPS.values()]
    elif sub in POPULAR_APPS:
        targets = [POPULAR_APPS[sub][1]]
    else:
        print("[UYARI] Geçersiz seçim.", file=sys.stderr)
        return 1

    if not check_flathub_ready():
        return 1

    failures = 0
    for app in targets:
        print(f">> Kuruluyor: {app}...")
        result = subprocess.run(["flatpak", "install", "-y", "flathub", app], check=False)
        if result.returncode != 0:
            failures += 1
            print(f"[HATA] {app} kurulamadı (çıkış: {result.returncode}; ağ/depo durumunu kontrol edin).", file=sys.stderr)
    return 1 if failures else 0


def change_wallpaper(profile: str, script_path: Path = CAELESTIA_ENV_SCRIPT) -> int:
    if profile != "caelestia":
        print("\n>> Plasma profilinde duvar kağıdı KDE Sistem Ayarları üzerinden değiştirilir.")
        return 0
    if not script_path.is_file() or not os.access(script_path, os.X_OK):
        print(f"[HATA] Caelestia duvar kağıdı betiği bulunamadı veya çalıştırılamıyor: {script_path}", file=sys.stderr)
        return 1
    print("\n>> Duvar kağıdı ve Material 3 renkleri senkronize ediliyor...")
    try:
        result = subprocess.run([str(script_path), "random-wallpaper"], check=False)
    except OSError as error:
        print(f"[HATA] Duvar kağıdı betiği çalıştırılamadı: {error}", file=sys.stderr)
        return 1
    if result.returncode != 0:
        print(f"[UYARI] Duvar kağıdı değiştirilemedi (çıkış: {result.returncode}).", file=sys.stderr)
    return result.returncode


def launch_discover() -> int:
    if shutil.which("plasma-discover") is None:
        print("[HATA] plasma-discover bulunamadı.", file=sys.stderr)
        return 127
    try:
        subprocess.Popen(["plasma-discover"])
        return 0
    except OSError as error:
        print(f"[HATA] Discover açılamadı: {error}", file=sys.stderr)
        return 1


def show_shortcuts(profile: str) -> None:
    if profile == "plasma":
        print("""
  ======================================================
               NoxOS Plasma Temel Kısayolları
  ======================================================
   Meta                : Uygulama Başlatıcı
   Ctrl + Alt + T      : Konsole Terminali Aç
   Meta + E            : Dolphin Dosya Yöneticisi
   Meta + V            : Pano Geçmişi (Klipper)
   Meta + L            : Ekranı Kilitle
   Print               : Ekran Görüntüsü (Spectacle)
  ======================================================
        """)
    else:
        print("""
  ======================================================
             NoxOS Caelestia Temel Kısayolları
  ======================================================
   Super + Enter       : Kitty Terminali Aç
   Super + Space       : Caelestia Uygulama Başlatıcı
   Super + V           : Pano Kopyalama Geçmişi (Cliphist)
   Super + W           : Duvar Kağıdı ve Renkleri Değiştir
   Super + S           : Scratchpad Göster/Gizle
   Super + Shift + S   : Pencereyi Scratchpad'e Taşı
   Super + E           : Thunar Dosya Yöneticisi
   Super + Q           : Aktif Pencereyi Kapat
   Super + X / Esc     : Güç ve Çıkış Menüsü
   Print               : Alan Ekran Görüntüsü (Swappy)
   Super + Print       : Tam Ekran Görüntüsü (Swappy)
  ======================================================
        """)
    input("Devam etmek için Enter'a basın...")


def configure_zapret2(
    presets_file: Path | None = None,
    preset_tool: Path = Path("/usr/libexec/noxos-zapret2-preset"),
) -> int:
    repo_presets = Path(__file__).resolve().parents[1] / "configs" / "etc" / "zapret2" / "presets.json"
    source = presets_file or (Path("/etc/zapret2/presets.json") if Path("/etc/zapret2/presets.json").is_file() else repo_presets)
    if not source.is_file():
        print(f"[HATA] Zapret2 preset listesi bulunamadı: {source}", file=sys.stderr)
        return 1
    try:
        entries = json.loads(source.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        print(f"[HATA] Zapret2 preset listesi okunamadı: {error}", file=sys.stderr)
        return 1

    print("\n>> Zapret2 Profilleri:")
    print("  0) Devre Dışı")
    for index, preset in enumerate(entries, start=1):
        print(f" {index:>2}) {preset['label']}")
    choice = input(f"\nSeçiminiz (0-{len(entries)}): ").strip()
    if not choice:
        return 0
    if choice == "0":
        selected_id = "none"
    elif choice.isdigit() and 1 <= int(choice) <= len(entries):
        selected_id = entries[int(choice) - 1]["id"]
    else:
        print("[UYARI] Geçersiz Zapret2 seçimi.", file=sys.stderr)
        return 1

    if not preset_tool.is_file():
        print(f"[HATA] Zapret2 ayar aracı bulunamadı: {preset_tool}", file=sys.stderr)
        return 127

    tool_cmd = [str(preset_tool), "--root", "/", "--preset", selected_id]
    if os.geteuid() != 0:
        if shutil.which("pkexec") is not None:
            tool_cmd = ["pkexec", *tool_cmd]
        elif shutil.which("sudo") is not None:
            tool_cmd = ["sudo", *tool_cmd]
        else:
            print("[HATA] Yetki yükseltme aracı (pkexec veya sudo) bulunamadı.", file=sys.stderr)
            return 127

    try:
        result = subprocess.run(tool_cmd, check=False)
    except OSError as error:
        print(f"[HATA] Zapret2 ayarı uygulanamadı: {error}", file=sys.stderr)
        return 1
    if result.returncode == 0 and shutil.which("systemctl") is not None and os.path.isdir("/run/systemd/system"):
        action = "disable" if selected_id == "none" else "restart"
        service_cmd = ["systemctl", action, "zapret2.service"]
        if os.geteuid() != 0 and shutil.which("pkexec") is not None:
            service_cmd = ["pkexec", *service_cmd]
        elif os.geteuid() != 0 and shutil.which("sudo") is not None:
            service_cmd = ["sudo", *service_cmd]
        subprocess.run(service_cmd, check=False)
    return result.returncode


def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", choices=("auto", "caelestia", "plasma"), default="auto")
    parser.add_argument("--autostart", action="store_true", help="Daha önce kapatıldıysa sihirbazı atla.")
    parser.add_argument("--state-dir", type=Path, help="Durum dosyasının saklanacağı dizin.")
    args = parser.parse_args(argv)

    marker = get_welcome_marker(args.state_dir)
    if args.autostart and marker.is_file():
        return 0

    profile = detect_profile(args.profile)
    while True:
        print_banner(profile)
        show_menu(profile)
        choice = input("Lütfen bir seçenek girin [1-8]: ").strip()

        if choice == "1":
            run_system_upgrade()
        elif choice == "2":
            install_popular_apps()
        elif choice == "3":
            change_wallpaper(profile)
        elif choice == "4":
            show_shortcuts(profile)
        elif choice == "5":
            launch_discover()
        elif choice == "6":
            configure_zapret2()
        elif choice == "7":
            if mark_welcome_done(marker):
                print("Karşılama sihirbazı sonraki oturumlarda otomatik açılmayacak.")
        elif choice == "8":
            print("NoxOS oturumuna devam ediliyor.")
            return 0
        else:
            print("[UYARI] Geçersiz seçim. Lütfen 1-8 arasında bir değer girin.", file=sys.stderr)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (EOFError, KeyboardInterrupt):
        print("\nÇıkış yapıldı.")
        sys.exit(0)
