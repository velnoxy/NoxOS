# NoxOS canlı oturum: tty1'de oturum açılınca Hyprland masaüstünü başlatır.
# Yalnızca canlı ortamda (/etc/noxos/session-mode) ve grafik oturum yokken çalışır.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${SSH_CONNECTION:-}" ] && [ "$(tty 2>/dev/null)" = /dev/tty1 ] \
    && [ "$(id -un)" = noxos ] && grep -qx 'mode=live' /etc/noxos/session-mode 2>/dev/null; then
    export XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_DESKTOP=Hyprland XDG_SESSION_TYPE=wayland
    if command -v start-hyprland >/dev/null 2>&1; then
        exec start-hyprland
    fi
    exec Hyprland
fi
