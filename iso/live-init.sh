#!/bin/sh
PATH=/bin:/sbin:/usr/bin:/usr/sbin
export PATH

fail() {
    printf '[NoxOS] %s\n' "$*" >&2
    if [ -c /dev/ttyS0 ]; then
        printf '[NoxOS] %s\n' "$*" > /dev/ttyS0 2>/dev/null || true
    fi
    exec /bin/sh
}

mkdir -p /dev /proc /sys /run /newroot || fail 'Initramfs dizinleri oluşturulamadı.'
mount -t devtmpfs devtmpfs /dev || fail 'devtmpfs bağlanamadı.'
if [ -c /dev/console ]; then
    exec </dev/console >/dev/console 2>&1
fi
mount -t proc proc /proc || fail 'proc bağlanamadı.'
mount -t sysfs sysfs /sys || fail 'sysfs bağlanamadı.'
mount -t tmpfs -o mode=0755,size=75% tmpfs /run || fail 'Canlı RAM dosya sistemi bağlanamadı.'
if [ -x /load-modules ]; then
    /load-modules || fail 'Canlı açılış için gerekli modüller yüklenemedi.'
fi

verify_media=0
boot_mode=normal
if [ -r /proc/cmdline ]; then
    IFS= read -r cmdline < /proc/cmdline || cmdline=
    for token in $cmdline; do
        case "$token" in
            noxos.verify=1) verify_media=1 ;;
            noxos.rescue=1) boot_mode=rescue ;;
            noxos.safe_graphics=1) boot_mode=safe_graphics ;;
        esac
    done
fi

mounts=/run/noxos/live
mkdir -p "$mounts/media" "$mounts/squashfs" "$mounts/upper" "$mounts/work" ||
    fail 'Canlı kök dizinleri oluşturulamadı.'

remaining=30
while [ "$remaining" -gt 0 ]; do
    live_device=$(findfs LABEL=NOXOS_LIVE 2>/dev/null) && [ -b "$live_device" ] && break
    live_device=
    remaining=$((remaining - 1))
    sleep 1
done
[ -n "$live_device" ] || fail 'NOXOS_LIVE medyası bulunamadı.'

mount -t iso9660 -o ro "$live_device" "$mounts/media" || fail 'Canlı medya bağlanamadı.'
squash_file=$mounts/media/live/filesystem.squashfs
[ -f "$squash_file" ] || fail 'Canlı medyada filesystem.squashfs bulunamadı.'

if [ "$verify_media" = 1 ]; then
    checksum_file=$mounts/media/live/filesystem.sha256
    [ -f "$checksum_file" ] || fail 'Medya doğrulama manifesti (filesystem.sha256) bulunamadı.'
    (cd "$mounts/media/live" && sha256sum -c filesystem.sha256) ||
        fail 'Canlı medya bütünlük doğrulaması başarısız.'
    if [ -c /dev/ttyS0 ]; then
        printf '%s\n' 'NOXOS_MEDIA_VERIFIED' > /dev/ttyS0 2>/dev/null || true
    fi
fi

mount -t squashfs -o loop,ro "$squash_file" "$mounts/squashfs" || fail 'SquashFS bağlanamadı.'
mount -t overlay overlay -o "lowerdir=$mounts/squashfs,upperdir=$mounts/upper,workdir=$mounts/work" /newroot ||
    fail 'Canlı OverlayFS kökü bağlanamadı.'

printf '%s\n' "$boot_mode" > /run/noxos/boot-mode
for directory in dev sys run proc; do
    mkdir -p "/newroot/$directory" || fail "$directory hedef dizini oluşturulamadı."
done
for directory in dev sys run proc; do
    mount --move "/$directory" "/newroot/$directory" || fail "$directory hedef köke taşınamadı."
done
exec switch_root /newroot /sbin/init
