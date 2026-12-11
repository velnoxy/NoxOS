# NoxOS canlı oturum: tty1'de oturum açılınca Hyprland masaüstünü başlatır.
# Yalnızca canlı ortamda (/etc/noxos/session-mode) ve grafik oturum yokken çalışır.
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${SSH_CONNECTION:-}" ] && [ "$(tty 2>/dev/null)" = /dev/tty1 ] \
    && [ "$(id -un)" = noxos ] && grep -qx 'mode=live' /etc/noxos/session-mode 2>/dev/null; then
    export XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_DESKTOP=Hyprland XDG_SESSION_TYPE=wayland
    # NVIDIA sürücüsü seçili açılış (GRUB: noxos.gpu=nvidia). Sistemde NVIDIA'dan başka ekran GPU'su yoksa (ör. BIOS'ta
    # yalnız dGPU modu) oturum NVIDIA'da çalışmalı; melez durumda masaüstü iGPU'da kalır ve uygulamalar prime-run ile
    # yönlendirilir.
    if grep -qw 'noxos.gpu=nvidia' /proc/cmdline 2>/dev/null; then
        other_gpu=0 nv_card=
        for vendor in /sys/class/drm/card[0-9]*/device/vendor; do
            [ -r "$vendor" ] || continue
            card=${vendor#/sys/class/drm/}; card=${card%%/*}
            if [ "$(cat "$vendor")" = 0x10de ]; then nv_card=/dev/dri/$card; else other_gpu=1; fi
        done
        if [ "$other_gpu" = 0 ] && [ -n "$nv_card" ]; then
            export GBM_BACKEND=nvidia-drm __GLX_VENDOR_LIBRARY_NAME=nvidia
            # Hyprland (aquamarine) yalnız NVIDIA kartını kullansın; simpledrm gibi diğer DRM aygıtlarıyla karışmasın.
            export AQ_DRM_DEVICES=$nv_card
        fi
    fi
    if command -v start-hyprland >/dev/null 2>&1; then
        exec start-hyprland
    fi
    exec Hyprland
fi
