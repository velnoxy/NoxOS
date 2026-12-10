# NoxOS canlı oturum: tty1'de oturum açılınca Hyprland masaüstünü başlatır.
# Yalnızca canlı ortamda (/etc/noxos/session-mode) ve grafik oturum yokken çalışır.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${SSH_CONNECTION:-}" ] && [ "$(tty 2>/dev/null)" = /dev/tty1 ] \
    && [ "$(id -un)" = noxos ] && grep -qx 'mode=live' /etc/noxos/session-mode 2>/dev/null; then
    export XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_DESKTOP=Hyprland XDG_SESSION_TYPE=wayland
    # NVIDIA sürücüsü seçili açılış (GRUB: noxos.gpu=nvidia). Sistemde NVIDIA'dan başka ekran GPU'su yoksa (ör. BIOS'ta
    # yalnız dGPU modu) oturum NVIDIA'da çalışmalı; melez durumda masaüstü iGPU'da kalır ve uygulamalar prime-run ile
    # yönlendirilir.
    if grep -qw 'noxos.gpu=nvidia' /proc/cmdline 2>/dev/null; then
        other_gpu=0
        for vendor in /sys/class/drm/card[0-9]*/device/vendor; do
            [ -r "$vendor" ] || continue
            [ "$(cat "$vendor")" = 0x10de ] || other_gpu=1
        done
        if [ "$other_gpu" = 0 ]; then
            export GBM_BACKEND=nvidia-drm __GLX_VENDOR_LIBRARY_NAME=nvidia
        fi
    fi
    if command -v start-hyprland >/dev/null 2>&1; then
        exec start-hyprland
    fi
    exec Hyprland
fi
