#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

usage() {
    printf 'Kullanım: 08-install-configs.sh HEDEF_KÖK [--profile common|caelestia|plasma] [--nvidia] [--live] [--zapret2-preset ID|none]\n' >&2
    exit 1
}

[[ $# -ge 1 ]] || usage
root=$(realpath -m -- "$1")
shift
[[ $root != / && -d $root ]] || die 'Geçerli bir ayrı hedef kök dizini gerekli.'

profile=caelestia
nvidia=0
live=0
zapret2_preset=none
while [[ $# -gt 0 ]]; do
    case $1 in
        --profile)
            [[ $# -ge 2 ]] || usage
            profile=$2
            shift 2
            ;;
        --nvidia)
            nvidia=1
            shift
            ;;
        --live)
            live=1
            shift
            ;;
        --zapret2-preset)
            [[ $# -ge 2 ]] || usage
            zapret2_preset=$2
            shift 2
            ;;
        *)
            usage
            ;;
    esac
done

case $profile in
    common|caelestia|plasma) ;;
    *) die "Bilinmeyen masaüstü profili: $profile" ;;
esac

scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
configs=$(realpath -e -- "$scripts/../configs")
installer_dir=$(realpath -e -- "$scripts/../installer")
nox_cli=$(realpath -e -- "$scripts/../packaging/nox/nox.py")
nox_universal=$(realpath -e -- "$scripts/../packaging/nox/universal.py")

install_file_into_root() {
    local mode=$1
    local src=$2
    local rel=$3
    local dest=$root/${rel#/}
    local parent
    [[ -f $src ]] || die "Yapılandırma kaynağı bulunamadı: $src"
    parent=$(dirname -- "$dest")
    mkdir -p -- "$parent"
    local resolved_parent
    resolved_parent=$(realpath -e -- "$parent")
    [[ $resolved_parent == "$root" || $resolved_parent == "$root/"* ]] ||
        die "Hedef yol kök dışına çıkıyor: $rel"
    [[ ! -L $dest ]] || rm -f -- "$dest"
    install -m "$mode" "$src" "$dest"
}

install_into_root() {
    install_file_into_root "$1" "$configs/$2" "$3"
}

# Ortak sistem yapılandırmaları
install_into_root 0644 etc/os-release usr/lib/os-release
mkdir -p -- "$root/etc"
ln -sfn ../usr/lib/os-release "$root/etc/os-release"

install_into_root 0644 etc/dnf/dnf.conf etc/dnf/dnf.conf
install_into_root 0644 etc/yum.repos.d/noxos.repo etc/yum.repos.d/noxos.repo
install_into_root 0644 etc/pki/rpm-gpg/RPM-GPG-KEY-noxos etc/pki/rpm-gpg/RPM-GPG-KEY-noxos
install_into_root 0644 etc/containers/registries.conf etc/containers/registries.conf
install_into_root 0644 etc/containers/policy.json etc/containers/policy.json
install_into_root 0644 etc/rpm/macros.noxos etc/rpm/macros.noxos
install_into_root 0644 etc/hostname etc/hostname
install_into_root 0644 etc/hosts etc/hosts
install_into_root 0644 etc/nsswitch.conf etc/nsswitch.conf
ln -sfn /run/systemd/resolve/stub-resolv.conf "$root/etc/resolv.conf"
install_into_root 0644 etc/locale.conf etc/locale.conf
install_into_root 0644 etc/vconsole.conf etc/vconsole.conf
install_into_root 0644 etc/fonts/local.conf etc/fonts/local.conf
install_into_root 0644 etc/profile etc/profile
install_into_root 0644 etc/profile.d/noxos-shell.sh etc/profile.d/noxos-shell.sh
install_into_root 0644 etc/systemd/zram-generator.conf etc/systemd/zram-generator.conf
install_into_root 0755 etc/systemd/noxos-zram-setup.sh usr/libexec/noxos-zram-setup
install_into_root 0644 etc/systemd/system/noxos-zram.service etc/systemd/system/noxos-zram.service
mkdir -p -- "$root/etc/systemd/system/multi-user.target.wants" "$root/etc/systemd/system/sysinit.target.wants"
ln -sfn /etc/systemd/system/noxos-zram.service "$root/etc/systemd/system/multi-user.target.wants/noxos-zram.service"
ln -sfn /usr/lib/systemd/system/systemd-resolved.service "$root/etc/systemd/system/sysinit.target.wants/systemd-resolved.service"
ln -sfn /usr/lib/systemd/system/systemd-timesyncd.service "$root/etc/systemd/system/sysinit.target.wants/systemd-timesyncd.service"
ln -sfn /usr/lib/systemd/system/systemd-networkd.service "$root/etc/systemd/system/multi-user.target.wants/systemd-networkd.service"
install_into_root 0644 etc/systemd/network/20-wired.network etc/systemd/network/20-wired.network
install_into_root 0644 etc/systemd/logind.conf.d/lid-switch.conf etc/systemd/logind.conf.d/lid-switch.conf
install_into_root 0644 etc/systemd/timesyncd.conf.d/ntp.conf etc/systemd/timesyncd.conf.d/ntp.conf
install_into_root 0644 etc/systemd/resolved.conf.d/dns.conf etc/systemd/resolved.conf.d/dns.conf
install_into_root 0644 etc/systemd/system.conf.d/10-timeouts.conf etc/systemd/system.conf.d/10-timeouts.conf
install_into_root 0644 etc/systemd/system-preset/80-noxos.preset etc/systemd/system-preset/80-noxos.preset
install_into_root 0644 etc/sddm.conf.d/10-noxos-wayland.conf etc/sddm.conf.d/10-noxos-wayland.conf
install_into_root 0644 etc/security/limits.d/99-noxos-pipewire.conf etc/security/limits.d/99-noxos-pipewire.conf
install_into_root 0755 etc/flatpak/flathub.setup.sh etc/flatpak/flathub.setup.sh
install_into_root 0644 etc/xdg/mimeapps.list etc/xdg/mimeapps.list
install_into_root 0440 etc/sudoers.d/10-wheel etc/sudoers.d/10-wheel
install_into_root 0644 etc/sysctl.d/99-noxos.conf etc/sysctl.d/99-noxos.conf
install_into_root 0644 etc/NetworkManager/conf.d/wifi-backend.conf etc/NetworkManager/conf.d/wifi-backend.conf
install_into_root 0644 etc/plymouth/plymouthd.conf etc/plymouth/plymouthd.conf
install_into_root 0644 plymouth/noxos/noxos.plymouth usr/share/plymouth/themes/noxos/noxos.plymouth
install_into_root 0644 plymouth/noxos/noxos.script usr/share/plymouth/themes/noxos/noxos.script
install_into_root 0644 quickshell/noxos-splash/shell.qml etc/xdg/quickshell/noxos-splash/shell.qml
install_into_root 0644 live/plymouth-quit-retain.conf etc/systemd/system/plymouth-quit.service.d/10-noxos-retain-splash.conf
install_into_root 0644 plymouth/noxos/logo.png usr/share/plymouth/themes/noxos/logo.png
# Animasyon görselleri (yörünge, iğneler, yıldız, yazı, dalgalı çubuk kareleri): scripts/gen-plymouth-theme.py çıktısı.
for png in "$configs"/plymouth/noxos/*.png; do
    name=${png##*/}
    [[ $name == logo.png ]] && continue
    install_into_root 0644 "plymouth/noxos/$name" "usr/share/plymouth/themes/noxos/$name"
done
install_into_root 0644 fastfetch/config.jsonc etc/xdg/fastfetch/config.jsonc
install_into_root 0644 fastfetch/noxos.ascii etc/xdg/fastfetch/noxos.ascii
install_into_root 0755 fastfetch/noxos-fastfetch usr/bin/noxos-fastfetch
install_into_root 0644 fastfetch/logo-anim.frames usr/share/noxos/fastfetch/logo-anim.frames
install_into_root 0644 fastfetch/config.jsonc etc/skel/.config/fastfetch/config.jsonc
install_into_root 0644 starship/starship.toml etc/skel/.config/starship.toml
install_into_root 0644 kitty/kitty.conf etc/skel/.config/kitty/kitty.conf
install_into_root 0644 kitty/colors.conf etc/skel/.config/kitty/colors.conf
install_file_into_root 0755 "$installer_dir/noxos-welcome.py" usr/bin/noxos-welcome
install_file_into_root 0755 "$nox_cli" usr/bin/nox
install_file_into_root 0644 "$nox_universal" usr/libexec/noxos/universal.py
install_into_root 0644 desktop/noxos-welcome.desktop usr/share/applications/noxos-welcome.desktop
install_into_root 0644 etc/zapret2/presets.json etc/zapret2/presets.json
install_into_root 0644 etc/zapret2/noxos.conf etc/zapret2/noxos.conf
install_into_root 0755 etc/zapret2/apply-preset.py usr/libexec/noxos-zapret2-preset
install_into_root 0755 etc/zapret2/noxos-zapret2-run.sh usr/libexec/noxos-zapret2-run
install_into_root 0755 etc/zapret2/zapret2.sh usr/bin/zapret2
install_into_root 0644 etc/systemd/system/zapret2.service etc/systemd/system/zapret2.service
if [[ $zapret2_preset != none ]]; then
    python3 -B "$root/usr/libexec/noxos-zapret2-preset" --root "$root" --preset "$zapret2_preset"
fi

# Profil seçimi: Hyprland + Caelestia veya KDE Plasma portal/oturum dosyaları ayrılır.
if [[ $profile == caelestia ]]; then
    install_into_root 0755 caelestia/caelestia-env.sh etc/caelestia/caelestia-env.sh
    install_into_root 0644 caelestia/default.png usr/share/backgrounds/noxos/default.png
    install_into_root 0644 hyprland/hyprland.lua etc/skel/.config/hypr/hyprland.lua
    install_into_root 0644 matugen/config.toml etc/skel/.config/matugen/config.toml
    install_into_root 0644 matugen/templates/hyprland-colors.conf etc/skel/.config/matugen/templates/hyprland-colors.conf
    install_into_root 0644 matugen/templates/kitty-colors.conf etc/skel/.config/matugen/templates/kitty-colors.conf
    install_into_root 0644 etc/xdg/xdg-desktop-portal/hyprland-portals.conf etc/xdg/xdg-desktop-portal/hyprland-portals.conf
elif [[ $profile == plasma ]]; then
    install_into_root 0644 etc/xdg/xdg-desktop-portal/kde-portals.conf etc/xdg/xdg-desktop-portal/kde-portals.conf
fi

# Donanım seçimi: NVIDIA ayarları yalnız açık --nvidia seçildiğinde uygulanır.
if [[ $nvidia == 1 ]]; then
    install_into_root 0644 etc/modprobe.d/nvidia.conf etc/modprobe.d/nvidia.conf
    install_into_root 0644 etc/modules-load.d/nvidia.conf etc/modules-load.d/nvidia.conf
    install_into_root 0644 etc/environment.d/nvidia-wayland.conf etc/environment.d/nvidia-wayland.conf
    install_into_root 0644 etc/systemd/system-preset/85-noxos-nvidia.preset etc/systemd/system-preset/85-noxos-nvidia.preset
fi

install_into_root 0644 etc/dracut.conf.d/10-noxos.conf etc/dracut.conf.d/10-noxos.conf
# pkexec kullanicinin kabugunu /etc/shells icinde arar; dosya olmadan kurucu (pkexec) acilmaz.
install_into_root 0644 etc/shells etc/shells

# Canlı oturum ile kurulu sistem ayrımı: live autologin ve kurucu kurulu sisteme taşınmaz.
if [[ $live == 1 ]]; then
    mkdir -p -- "$root/etc/noxos"
    printf 'mode=live\nprofile=%s\n' "$profile" > "$root/etc/noxos/session-mode"
    chmod 0644 "$root/etc/noxos/session-mode"
    install_into_root 0644 live/sddm-autologin.conf etc/sddm.conf.d/20-live-autologin.conf
    install_into_root 0644 live/getty-autologin.conf etc/systemd/system/getty@tty1.service.d/20-noxos-live-autologin.conf
    install_into_root 0644 live/noxos-live-session.sh etc/profile.d/noxos-live-session.sh
    install_into_root 0755 live/noxos-launch-installer.sh usr/libexec/noxos-launch-installer
    install_into_root 0644 live/noxos-install.desktop usr/share/applications/noxos-install.desktop
    install_into_root 0644 live/49-noxos-live-installer.rules etc/polkit-1/rules.d/49-noxos-live-installer.rules
    install_into_root 0644 live/noxos-live-autostart.desktop etc/xdg/autostart/noxos-live-installer.desktop
    install_file_into_root 0644 "$installer_dir/calamares/settings.conf" etc/calamares/settings.conf
    install_file_into_root 0644 "$installer_dir/calamares/branding/noxos/branding.desc" etc/calamares/branding/noxos/branding.desc
    install_file_into_root 0644 "$installer_dir/calamares/branding/noxos/show.qml" etc/calamares/branding/noxos/show.qml
    for module_conf in "$installer_dir"/calamares/modules/*.conf; do
        install_file_into_root 0644 "$module_conf" "etc/calamares/modules/${module_conf##*/}"
    done
else
    install_into_root 0644 desktop/noxos-welcome-autostart.desktop etc/xdg/autostart/noxos-welcome.desktop
fi

printf 'NoxOS yapılandırmaları kuruldu (%s, profil=%s, nvidia=%s, live=%s).\n' \
    "$root" "$profile" "$nvidia" "$live"
