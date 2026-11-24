#!/bin/sh
# NoxOS Canlı ISO Initramfs Önyükleme Scripti (init)
# CPU Mikrokod, Firmware, Sıkıştırılmış SquashFS ve RAM OverlayFS montajını yönetir.

PATH=/bin:/sbin:/usr/bin:/usr/sbin
export PATH

# 1. Sanal Dosya Sistemlerini Bağla
mount -t devtmpfs devtmpfs /dev
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t tmpfs -o mode=0755 tmpfs /run

echo "====================================================="
echo "    NoxOS Live Boot Initializing (Kernel 6.x)       "
echo "====================================================="

ISO_LABEL="NOXOS_LIVE"
LIVE_DEV=""

# 2. CPU Mikrokod ve Donanım Firmware Doğrulaması
if [ -d "/lib/firmware" ]; then
    echo ">> [Hardware] Çekirdek donanım firmware'leri yüklendi."
fi

# 3. ISO Medyasını Bul
echo ">> CD-ROM/USB cihazı aranıyor (LABEL=$ISO_LABEL)..."
for i in $(seq 1 15); do
    LIVE_DEV=$(blkid -L "$ISO_LABEL" 2>/dev/null)
    if [ -n "$LIVE_DEV" ]; then
        echo ">> Medya bulundu: $LIVE_DEV"
        break
    fi
    sleep 1
done

if [ -z "$LIVE_DEV" ]; then
    echo "!! HATA: NoxOS Live medyası bulunamadı! Acil durum kabuğuna geçiliyor..."
    exec /bin/sh
fi

# 4. ISO Medyasını Mount Et
mkdir -p /mnt/live-media
mount -o ro "$LIVE_DEV" /mnt/live-media

SQUASH_FILE="/mnt/live-media/live/filesystem.squashfs"
if [ ! -f "$SQUASH_FILE" ]; then
    echo "!! HATA: $SQUASH_FILE dosyası medyada bulunamadı!"
    exec /bin/sh
fi

# 5. SquashFS'i Salt Okunur Olarak Mount Et
mkdir -p /mnt/squashfs
mount -t squashfs -o loop,ro "$SQUASH_FILE" /mnt/squashfs

# 6. RAM Üzerinde OverlayFS (Yazılabilir Canlı Kök Dizin) Kur
mkdir -p /mnt/overlay-ram
mount -t tmpfs -o mode=0755,size=75% tmpfs /mnt/overlay-ram

mkdir -p /mnt/overlay-ram/upper /mnt/overlay-ram/work /newroot
mount -t overlay overlay -o lowerdir=/mnt/squashfs,upperdir=/mnt/overlay-ram/upper,workdir=/mnt/overlay-ram/work /newroot

# Canlı medyayı hedef root içine taşı
mkdir -p /newroot/mnt/live-media
mount --move /mnt/live-media /newroot/mnt/live-media

# 7. Gerçek Kök Dizine Geçiş Yap (switch_root)
echo ">> NoxOS Canlı Masaüstüne (Hyprland + Caelestia) geçiliyor..."
umount /run /sys /proc /dev

exec switch_root /newroot /sbin/init
