#!/bin/sh
# NoxOS Caelestia Shell & Hyprland Başlatıcı Scripti
# Dinamik Matugen renk motorunu, SWWW arka planını ve Quickshell kabuğunu birbirine bağlar.

# 1. Duvar Kağıdı ve Renk Senkronizasyon Fonksiyonu
set_wallpaper_and_theme() {
    WALLPAPER="$1"
    if [ -f "$WALLPAPER" ]; then
        # SWWW ile animasyonlu duvar kağıdı geçişi
        swww img "$WALLPAPER" --transition-type wave --transition-duration 1.2

        # Matugen ile anlık Material 3 renk üretimi
        if command -v matugen >/dev/null 2>&1; then
            matugen image "$WALLPAPER"
            echo ">> [NoxOS-Caelestia] Renk paleti duvar kağıdıyla senkronize edildi."
        fi
    fi
}

# 2. Medya ve Ses Kontrol Kısayolları (playerctl)
# Klavye medya tuşlarını Caelestia ve MPRIS oynatıcılarına yönlendirir
alias play-pause="playerctl play-pause"
alias play-next="playerctl next"
alias play-prev="playerctl previous"

# 3. Parlaklık Kısayolları (brightnessctl)
alias bright-up="brightnessctl set +5%"
alias bright-down="brightnessctl set 5%-"
