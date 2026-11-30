#!/bin/sh
# NoxOS Caelestia Shell yönetim ve tema senkronizasyon betiği.

set -u

WALLPAPER_DIR="${NOXOS_WALLPAPER_DIR:-$HOME/Pictures/Wallpapers}"
DEFAULT_WALLPAPER="${NOXOS_DEFAULT_WALLPAPER:-/usr/share/backgrounds/noxos/default.png}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/noxos"
STATE_FILE="$STATE_DIR/current-wallpaper"

ensure_dirs() {
    mkdir -p -- "$WALLPAPER_DIR" "$STATE_DIR"
}

wait_for_swww() {
    command -v swww >/dev/null 2>&1 || return 1
    if swww query >/dev/null 2>&1; then
        return 0
    fi
    if command -v swww-daemon >/dev/null 2>&1; then
        swww-daemon >/dev/null 2>&1 &
        tries=10
        while [ "$tries" -gt 0 ]; do
            if swww query >/dev/null 2>&1; then
                return 0
            fi
            tries=$((tries - 1))
            sleep 0.2
        done
    fi
    return 1
}

ensure_default_wallpaper() {
    ensure_dirs
    if [ -z "$(ls -A "$WALLPAPER_DIR" 2>/dev/null)" ] && [ -f "$DEFAULT_WALLPAPER" ]; then
        cp -- "$DEFAULT_WALLPAPER" "$WALLPAPER_DIR/default.png"
    fi
}

apply_saved_wallpaper() {
    ensure_default_wallpaper
    if [ -f "$STATE_FILE" ]; then
        saved=$(cat -- "$STATE_FILE" 2>/dev/null || true)
        if [ -n "$saved" ] && [ -f "$saved" ]; then
            set_wallpaper "$saved"
            return $?
        fi
    fi
    if [ -f "$WALLPAPER_DIR/default.png" ]; then
        set_wallpaper "$WALLPAPER_DIR/default.png"
        return $?
    fi
    return 0
}

set_wallpaper() {
    target=${1:-}
    if [ -z "$target" ] || [ ! -f "$target" ]; then
        printf '[HATA] Görsel bulunamadı: %s\n' "$target" >&2
        return 1
    fi

    ensure_dirs
    if ! wait_for_swww; then
        printf '[HATA] swww arka plan servisi hazır değil.\n' >&2
        return 1
    fi

    swww img "$target" \
        --transition-type wave \
        --transition-duration 1.2 \
        --transition-fps 120 || return 1

    printf '%s\n' "$target" > "$STATE_FILE"

    if command -v matugen >/dev/null 2>&1; then
        matugen image "$target" -m dark || return 1
        if [ -f "$HOME/.config/kdeglobals" ] && command -v qdbus6 >/dev/null 2>&1; then
            qdbus6 org.kde.KGlobalSettings /KGlobalSettings org.kde.KGlobalSettings.notifyChange 0 0 2>/dev/null || true
        fi
        if command -v hyprctl >/dev/null 2>&1; then
            hyprctl reload >/dev/null 2>&1 || true
        fi
    fi
    return 0
}

random_wallpaper() {
    ensure_default_wallpaper
    random_img=$(find "$WALLPAPER_DIR" -type f \( -name '*.jpg' -o -name '*.png' -o -name '*.webp' \) | sort | shuf -n 1)
    if [ -z "$random_img" ]; then
        printf '[HATA] Duvar kağıdı bulunamadı: %s\n' "$WALLPAPER_DIR" >&2
        return 1
    fi
    set_wallpaper "$random_img"
}

show_clipboard() {
    if ! command -v cliphist >/dev/null 2>&1 || ! command -v rofi >/dev/null 2>&1 || ! command -v wl-copy >/dev/null 2>&1; then
        printf '[HATA] Pano araçları (cliphist, rofi, wl-copy) eksik.\n' >&2
        return 127
    fi
    selected=$(cliphist list | rofi -dmenu -p "Pano Geçmişi" -theme-str 'window {width: 600px; border-radius: 16px;}') || return 0
    if [ -n "$selected" ]; then
        printf '%s\n' "$selected" | cliphist decode | wl-copy
    fi
}

show_power_menu() {
    if command -v quickshell >/dev/null 2>&1 && [ -f /usr/share/caelestia-shell/power.qml ]; then
        quickshell -c /usr/share/caelestia-shell/power.qml && return 0
    fi
    if command -v wlogout >/dev/null 2>&1; then
        exec wlogout
    fi
    printf '[HATA] Güç menüsü (quickshell/wlogout) bulunamadı.\n' >&2
    return 127
}

case "${1:-}" in
    init)
        apply_saved_wallpaper
        ;;
    set-wallpaper)
        if [ $# -lt 2 ]; then
            printf 'Kullanım: caelestia-env.sh set-wallpaper <yol>\n' >&2
            exit 1
        fi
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
        printf 'Kullanım: caelestia-env.sh {init|set-wallpaper <yol>|random-wallpaper|clipboard|power}\n' >&2
        exit 1
        ;;
esac
