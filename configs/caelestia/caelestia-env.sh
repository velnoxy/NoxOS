#!/bin/sh
# NoxOS Caelestia Shell Tam Entegrasyon ve Yönetici Scripti
# Panel, Control Center, OSD, Duvar Kağıdı Galerisi, Pano ve Bildirimleri yönetir.

WALLPAPER_DIR="$HOME/Pictures/Wallpapers"
mkdir -p "$WALLPAPER_DIR"

# 1. İlk Açılış Öntanımlı Duvar Kağıdı Kontrolü
ensure_default_wallpaper() {
    if [ -z "$(ls -A "$WALLPAPER_DIR" 2>/dev/null)" ]; then
        # Sistem öntanımlı duvar kağıdını kopyala
        if [ -f "/usr/share/backgrounds/noxos/default.png" ]; then
            cp "/usr/share/backgrounds/noxos/default.png" "$WALLPAPER_DIR/default.png"
        fi
    fi
}

# 2. Duvar Kağıdı Değişimi ve Matugen Anlık Renk Üretimi
set_wallpaper() {
    TARGET_IMG="$1"
    if [ ! -f "$TARGET_IMG" ]; then
        echo "Hata: Görsel bulunamadı: $TARGET_IMG"
        return 1
    fi

    # SWWW ile GPU hızlandırmalı dalgalı geçiş
    swww img "$TARGET_IMG" \
        --transition-type wave \
        --transition-duration 1.2 \
        --transition-fps 120

    # Matugen ile Material 3 Renklerini Tüm Masaüstüne Dağıt
    if command -v matugen >/dev/null 2>&1; then
        # A) Caelestia QML / Quickshell renkleri
        matugen image "$TARGET_IMG" -m dark

        # B) KDE Discover ve Qt6 kdeglobals renk şeması
        if [ -f "$HOME/.config/kdeglobals" ]; then
            qdbus6 org.kde.KGlobalSettings /KGlobalSettings org.kde.KGlobalSettings.notifyChange 0 0 2>/dev/null || true
        fi

        # C) Hyprland dinamik kenarlık renkleri
        hyprctl reload 2>/dev/null || true
        echo ">> [Caelestia] Renkler duvar kağıdıyla senkronize edildi."
    fi
}

# 3. Rastgele Duvar Kağıdı Seçici (Super + W ile tetiklenebilir)
random_wallpaper() {
    RANDOM_IMG=$(find "$WALLPAPER_DIR" -type f \( -name "*.jpg" -o -name "*.png" -o -name "*.webp" \) | shuf -n 1)
    if [ -n "$RANDOM_IMG" ]; then
        set_wallpaper "$RANDOM_IMG"
    fi
}

# 4. Pano Geçmişi (Cliphist + Rofi/Caelestia Launcher)
show_clipboard() {
    if command -v cliphist >/dev/null 2>&1; then
        cliphist list | rofi -dmenu -p "📋 Pano Geçmişi" -theme-str 'window {width: 600px; border-radius: 16px;}' | cliphist decode | wl-copy
    fi
}

# 5. Güç / Çıkış Menüsü
show_power_menu() {
    # Caelestia Shell dahili power menüsü veya wlogout
    if command -v quickshell >/dev/null 2>&1; then
        quickshell -c /usr/share/caelestia-shell/power.qml || wlogout
    else
        wlogout
    fi
}

case "$1" in
    init)
        ensure_default_wallpaper
        ;;
    set-wallpaper)
        set_wallpaper "$2"
        ;;
    random-wallpaper)
        random_wallpaper
        ;;
    clipboard)
        show_clipboard
        ;;
    power)
        show_power_menu
        ;;
    *)
        echo "Kullanım: caelestia-env.sh {init|set-wallpaper <yol>|random-wallpaper|clipboard|power}"
        ;;
esac
