#!/bin/bash
# Hazırlanmış canlı kökü (07-stage-live-rootfs.sh + 08-install-configs.sh --profile caelestia --live çıktısı)
# açılabilir bir Hyprland + Caelestia masaüstüne tamamlar: noxos kullanıcısı, kullanıcı servisleri,
# yazı tipi ve veritabanı önbellekleri. Çalışan sistemde değil, yalnızca verilen kökte işlem yapar.
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 1 && $1 == /* ]] || die 'Kullanım: 14-stage-live-desktop.sh CANLI_KÖK (mutlak yol, root)'
root=$(realpath -e -- "$1")
[[ $root != / && -x $root/usr/bin/Hyprland && -f $root/etc/noxos/session-mode ]] ||
    die 'Hyprland kurulu ve --live ile yapılandırılmış bir canlı kök gerekli.'
grep -qx 'mode=live' "$root/etc/noxos/session-mode" || die 'Kök canlı modda değil.'

# Kök içinde komut çalıştırır; ortam temiz tutulur.
inroot() { chroot "$root" /usr/bin/env -i PATH=/usr/bin:/usr/sbin HOME=/root LC_ALL=C "$@"; }

# Grup ve kullanıcı: noxos (uid 1000), parolasız (yalnızca tty1 otomatik girişi; ağdan oturum açılamaz).
for group in wheel video audio input render; do
    inroot getent group "$group" >/dev/null || inroot groupadd -r "$group"
done
if ! inroot getent passwd noxos >/dev/null; then
    inroot useradd -m -u 1000 -s /bin/bash -G wheel,video,audio,input,render -c 'NoxOS Canlı Kullanıcı' noxos
fi
inroot passwd -d noxos >/dev/null
[[ -f $root/home/noxos/.config/hypr/hyprland.lua ]] || die 'Kullanıcı dizinine hyprland.lua kopyalanmadı (/etc/skel).'
# Canli oturumda kullanici parolasiz: bosta kalinca ekran kilitlenirse acilamaz. Bosta kilit ve uyku kapali.
install -d -m 0755 "$root/home/noxos/.config/caelestia"
printf '%s\n' '{"general": {"idle": {"lockBeforeSleep": false, "timeouts": []}}}' > "$root/home/noxos/.config/caelestia/shell.json"
chown -R 1000:1000 "$root/home/noxos"

# Oturum servisleri: ses (PipeWire), ağ, güç.
inroot systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service >/dev/null
# iwd (NetworkManager'ın kablosuz arka ucu) ve bluetooth açıkça etkinleştirilir: preset yalnızca kurulu sistemde uygulanır.
for unit in NetworkManager.service iwd.service bluetooth.service upower.service power-profiles-daemon.service; do
    [[ -e $root/usr/lib/systemd/system/$unit ]] && inroot systemctl enable "$unit" >/dev/null || true
done

# bluetooth.service yalnızca bluetooth.target'a bağlıdır (WantedBy); hedefi çeken udev kuralı bu imajda yok, bu yüzden
# bluetoothd hiç başlamıyordu. Aygıt yoksa ConditionPathIsDirectory=/sys/class/bluetooth hizmeti zararsızca atlar.
[[ -e $root/usr/lib/systemd/system/bluetooth.service ]] && inroot systemctl add-wants multi-user.target bluetooth.service >/dev/null || true

# Xwayland, XKB çıktı dizini olarak /var/lib/xkb kullanır.
install -d -m 0755 "$root/var/lib/xkb"

# Önbellekler: yazı tipi, GLib şemaları, MIME ve gdk-pixbuf yükleyicileri.
inroot fc-cache -f
[[ -x $root/usr/bin/glib-compile-schemas ]] && inroot glib-compile-schemas /usr/share/glib-2.0/schemas || true
[[ -x $root/usr/bin/update-mime-database ]] && inroot update-mime-database /usr/share/mime >/dev/null || true
[[ -x $root/usr/bin/gdk-pixbuf-query-loaders ]] && inroot gdk-pixbuf-query-loaders --update-cache || true
inroot ldconfig

printf 'Canlı masaüstü hazırlandı: %s (kullanıcı noxos, oturum Hyprland)\n' "$root"
