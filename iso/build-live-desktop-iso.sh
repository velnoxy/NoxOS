#!/bin/bash
# Hyprland + Caelestia masaüstüyle açılan canlı ISO üretir.
# Kullanım: build-live-desktop-iso.sh DERLEME_KÖKÜ KERNEL SÜRÜM MODÜL_KÖKÜ ÇIKTI_DİZİNİ
#   (KERNEL: vmlinuz, SÜRÜM: 6.16.1-noxos, MODÜL_KÖKÜ: --install-modules çıktısı)
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 5 ]] || die 'Kullanım: build-live-desktop-iso.sh DERLEME_KÖKÜ KERNEL SÜRÜM MODÜL_KÖKÜ ÇIKTI_DİZİNİ (root)'
build_root=$(realpath -e -- "$1")
kernel=$(realpath -e -- "$2")
release=$3
mod_root=$(realpath -e -- "$4")
output=$(realpath -m -- "$5")
source_dir=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
scripts=$source_dir/../scripts
configs=$source_dir/../configs
[[ -f $build_root/.noxos-build-root ]] || die 'Geçerli bir derleme kökü gerekli.'

mkdir -p -- "$output"
stage=$output/live-rootfs
[[ -e $stage ]] && die "Önceki hazırlık duruyor, silin: $stage"

bash "$scripts/07-stage-live-rootfs.sh" "$build_root" "$stage"
# Canlı oturumda Zapret2 otomatik açılır: NOXOS_ZAPRET2_PRESET (preset kimliği, varsayılan vodafone; none = kapalı). Aynı seçim
# Calamares'in shellprocess-zapret2 adımıyla kurulu sisteme de taşınır. Sonradan: `noxos-zapret set ID`.
bash "$scripts/08-install-configs.sh" "$stage" --profile caelestia --live --zapret2-preset "${NOXOS_ZAPRET2_PRESET:-vodafone}"
bash "$scripts/14-stage-live-desktop.sh" "$stage"
# Kurucu (Calamares: dracut, grub-mkconfig) hedefte /boot icinde cekirdek arar; imaja da koy.
install -Dm0644 -- "$kernel" "$stage/boot/vmlinuz-$release"

# Kurulum öz-sınaması (NOXOS_INSTALL_TEST=1; yalnızca test ISO'su): açılışta /dev/nvme0n1'i bölümleyip canlı sistemi
# kurar (Calamares modüllerinin yaptığı işi betikle yapar), dracut ve GRUB ile önyüklenebilir kılar, kapanır.
# Günlük ikinci seri porta (ttyS1) gider. Gerçek donanımda ASLA kullanılmaz: disk adı sabittir.
if [[ ${NOXOS_INSTALL_TEST:-0} == 1 ]]; then
    install -d "$stage/usr/libexec"
    cat > "$stage/usr/libexec/noxos-install-selftest" <<'INST'
#!/bin/sh
exec > /dev/ttyS1 2>&1
set -eu
disk=/dev/nvme0n1
[ -b "$disk" ] || { echo "SELFTEST_NO_DISK"; poweroff -f; }
echo "=== INSTALL_SELFTEST_BEGIN"
sfdisk "$disk" <<EOF
label: gpt
size=512M, type=U
type=L
EOF
udevadm settle; sleep 2
mkfs.vfat -F32 "${disk}p1" >/dev/null
mkfs.ext4 -q -F "${disk}p2"
mount "${disk}p2" /mnt
mkdir -p /mnt/boot/efi
mount "${disk}p1" /mnt/boot/efi
echo "--- kopyalama"
cp -ax /run/noxos/live/squashfs/. /mnt/
for f in etc/noxos/session-mode etc/sddm.conf.d/20-live-autologin.conf etc/systemd/system/getty@tty1.service.d/20-noxos-live-autologin.conf     etc/profile.d/noxos-live-session.sh etc/xdg/autostart/noxos-live-installer.desktop usr/share/applications/noxos-install.desktop     usr/libexec/noxos-launch-installer etc/polkit-1/rules.d/49-noxos-live-installer.rules; do rm -f "/mnt/$f"; done
rm -rf /mnt/etc/calamares /mnt/etc/systemd/system/multi-user.target.wants/noxos-install-selftest.service
rm -f /mnt/etc/systemd/system/noxos-install-selftest.service /mnt/usr/libexec/noxos-install-selftest
efi_uuid=$(blkid -s UUID -o value "${disk}p1"); root_uuid=$(blkid -s UUID -o value "${disk}p2")
printf 'UUID=%s / ext4 defaults 0 1
UUID=%s /boot/efi vfat umask=0077 0 2
' "$root_uuid" "$efi_uuid" > /mnt/etc/fstab
kver=$(uname -r)
cp /run/noxos/live/media/boot/vmlinuz "/mnt/boot/vmlinuz-$kver"
for d in dev proc sys run; do mount --bind "/$d" "/mnt/$d"; done
mount --bind /sys/firmware/efi/efivars /mnt/sys/firmware/efi/efivars 2>/dev/null || true
echo "--- dracut"
chroot /mnt dracut -f --no-hostonly --kver "$kver" "/boot/initramfs-$kver.img"
echo "--- grub"
printf 'GRUB_CMDLINE_LINUX="console=ttyS0,115200 console=tty0"
GRUB_TIMEOUT=1
' >> /mnt/etc/default/grub
chroot /mnt grub-install --target=x86_64-efi --efi-directory=/boot/efi --removable --no-nvram
chroot /mnt grub-mkconfig -o /boot/grub/grub.cfg
grep -c "initramfs-$kver" /mnt/boot/grub/grub.cfg
for d in sys/firmware/efi/efivars dev proc sys run; do umount "/mnt/$d" 2>/dev/null || true; done
umount /mnt/boot/efi /mnt
sync
echo "=== INSTALL_SELFTEST_DONE"
poweroff -f
INST
    chmod 0755 "$stage/usr/libexec/noxos-install-selftest"
    cat > "$stage/etc/systemd/system/noxos-install-selftest.service" <<'INST'
[Unit]
Description=NoxOS kurulum oz-sinamasi (yalniz test ISO'su)
After=multi-user.target
[Service]
ExecStart=/usr/libexec/noxos-install-selftest
[Install]
WantedBy=multi-user.target
INST
    ln -sfn ../noxos-install-selftest.service "$stage/etc/systemd/system/multi-user.target.wants/noxos-install-selftest.service"
fi

# Hata ayıklama (NOXOS_LIVE_DEBUG=1): açılıştan sonra süreç, oturum ve Hyprland günlüklerini ikinci seri porta (ttyS1) yazar.
if [[ ${NOXOS_LIVE_DEBUG:-0} == 1 ]]; then
    install -d "$stage/usr/libexec"
    cat > "$stage/usr/libexec/noxos-live-debug" <<'DBG'
#!/bin/sh
exec > /dev/ttyS1 2>&1
for wait in 40 50 60; do
    sleep "$wait"
    echo "=== DEBUG t+$wait ==="
    ps -eo pid,user,args | grep -E 'Hyprland|quickshell|caelestia|kitty|pipewire|start-hypr' | grep -v grep
    loginctl list-sessions --no-pager 2>&1
    ls -la /run/user/1000 2>&1 | head -12
    for log in /run/user/1000/hypr/*/hyprland.log; do echo "--- $log"; tail -60 "$log"; done 2>&1
    echo "--- journal"
    journalctl -b --no-pager -n 60 2>&1 | grep -i -E 'hypr|quickshell|caelestia|segfault|coredump|drm|gpu' | tail -20
    echo "--- dmesg"
    dmesg | grep -i -E 'drm|virtio_gpu|segfault|oom' | tail -12
done
# Paket yönetimi (ağ gerekir): depo erişimi, imza ve nox arayüzü.
echo "=== PAKET YONETIMI ==="
ip -brief addr 2>&1 | head -5
echo "--- dnf5 repo list"; timeout 120 dnf5 repo list 2>&1 | head -12
echo "--- nox search noxos"; timeout 180 nox search noxos 2>&1 | head -12
echo "--- nox list installed (ilk 5)"; timeout 120 nox list 2>&1 | head -5
echo "=== PAKET YONETIMI BITTI ==="
DBG
    chmod 0755 "$stage/usr/libexec/noxos-live-debug"
    cat > "$stage/etc/systemd/system/noxos-live-debug.service" <<'DBG'
[Unit]
Description=NoxOS canli masaustu hata ayiklama
After=multi-user.target
[Service]
ExecStart=/usr/libexec/noxos-live-debug
[Install]
WantedBy=multi-user.target
DBG
    ln -sfn ../noxos-live-debug.service "$stage/etc/systemd/system/multi-user.target.wants/noxos-live-debug.service"
fi

# Çekirdek modülleri (GPU sürücüleri dahil) ve bağımlılık dizini.
src_mods=$mod_root/lib/modules/$release
[[ -d $src_mods ]] || src_mods=$mod_root/usr/lib/modules/$release
[[ -d $src_mods ]] || die "Çekirdek modülleri bulunamadı: $mod_root"
mkdir -p -- "$stage/usr/lib/modules"
rm -rf -- "$stage/usr/lib/modules/$release"
cp -a -- "$src_mods" "$stage/usr/lib/modules/$release"
needs_depmod=0
[[ -f $stage/usr/lib/modules/$release/modules.dep ]] || needs_depmod=1

# NVIDIA sürücüsü (isteğe bağlı): NOXOS_NVIDIA_STAGE=07-build-nvidia.sh çıktısı. Modüller ve kullanıcı alanı imaja girer
# ama varsayılan açılışlarda YÜKLENMEZ (modprobe.d kara listesi): yalnız GRUB'daki "NVIDIA proprietary driver" girişi
# (noxos.gpu=nvidia) bir birimle bunları yükler. Böylece nvidia ve nouveau aynı GPU için yarışmaz.
if [[ -n ${NOXOS_NVIDIA_STAGE:-} ]]; then
    nv=$(realpath -e -- "$NOXOS_NVIDIA_STAGE")
    [[ -f $nv/lib/modules/$release/extra/nvidia.ko && -x $nv/usr/bin/nvidia-smi ]] ||
        die "NVIDIA hazırlık kökü eksik veya çekirdek sürümüyle uyuşmuyor: $nv"
    cp -a --no-preserve=ownership -- "$nv/lib/modules/$release/extra" "$stage/usr/lib/modules/$release/"
    cp -a --no-preserve=ownership -- "$nv/usr/." "$stage/usr/"
    install -Dm0644 -- "$source_dir/nvidia-live/10-noxos-nvidia-live.conf" "$stage/etc/modprobe.d/10-noxos-nvidia-live.conf"
    install -Dm0644 -- "$source_dir/nvidia-live/noxos-nvidia-live.service" "$stage/etc/systemd/system/noxos-nvidia-live.service"
    ln -sfn ../noxos-nvidia-live.service "$stage/etc/systemd/system/multi-user.target.wants/noxos-nvidia-live.service"
    needs_depmod=1
    chroot "$stage" /usr/bin/env -i PATH=/usr/bin:/usr/sbin /usr/sbin/ldconfig
fi
[[ $needs_depmod == 0 ]] || chroot "$stage" /usr/sbin/depmod -a "$release"

bash "$source_dir/build-initramfs.sh" "$stage" "$output/initramfs.img"
bash "$source_dir/build-iso.sh" "$stage" "$kernel" "$output/initramfs.img" "$output/noxos-live-desktop.iso"
printf 'Canlı masaüstü ISO hazır: %s\n' "$output/noxos-live-desktop.iso"
