#!/bin/sh
# NoxOS canlı oturum kurucu başlatıcısı: yalnızca canlı modda çalışır.

set -u

SESSION_MODE_FILE="${NOXOS_SESSION_MODE_FILE:-/etc/noxos/session-mode}"
BOOT_MODE_FILE="${NOXOS_BOOT_MODE_FILE:-/run/noxos/boot-mode}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/tmp}"
SHOWN_MARKER="$RUNTIME_DIR/noxos-live-installer.shown"
INSTALLER_BIN="${NOXOS_INSTALLER_BIN:-calamares}"

is_live_session() {
    [ -f "$SESSION_MODE_FILE" ] && grep -Fxq 'mode=live' "$SESSION_MODE_FILE"
}

focus_if_open() {
    if command -v hyprctl >/dev/null 2>&1 && command -v pgrep >/dev/null 2>&1; then
        if pgrep -x calamares >/dev/null 2>&1; then
            hyprctl dispatch focuswindow 'class:io.calamares.calamares' >/dev/null 2>&1 || true
            return 0
        fi
    fi
    return 1
}

if ! is_live_session; then
    printf '[HATA] Canlı kurucu yalnızca canlı oturumda başlatılabilir.\n' >&2
    exit 1
fi

if [ "${1:-}" = "--autostart" ]; then
    if [ -f "$BOOT_MODE_FILE" ] && [ "$(cat "$BOOT_MODE_FILE" 2>/dev/null || true)" = "rescue" ]; then
        exit 0
    fi
    if [ -f "$SHOWN_MARKER" ]; then
        exit 0
    fi
    mkdir -p -- "$RUNTIME_DIR"
    : > "$SHOWN_MARKER"
fi

if focus_if_open; then
    exit 0
fi

if command -v "$INSTALLER_BIN" >/dev/null 2>&1; then
    if command -v pkexec >/dev/null 2>&1; then
        # pkexec ortamı temizler: Wayland oturumuna bağlanmak için gerekli değişkenler açıkça aktarılır.
        exec pkexec env WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}" XDG_RUNTIME_DIR="$RUNTIME_DIR"             QT_QPA_PLATFORM=wayland "$INSTALLER_BIN"
    fi
    exec "$INSTALLER_BIN"
fi

printf '[HATA] Grafik kurucu (%s) bulunamadı.\n' "$INSTALLER_BIN" >&2
exit 127
