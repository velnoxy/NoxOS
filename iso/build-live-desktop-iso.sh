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
bash "$scripts/08-install-configs.sh" "$stage" --profile caelestia --live
bash "$scripts/14-stage-live-desktop.sh" "$stage"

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
[[ -f $stage/usr/lib/modules/$release/modules.dep ]] || chroot "$stage" /usr/sbin/depmod -a "$release"

bash "$source_dir/build-initramfs.sh" "$stage" "$output/initramfs.img"
bash "$source_dir/build-iso.sh" "$stage" "$kernel" "$output/initramfs.img" "$output/noxos-live-desktop.iso"
printf 'Canlı masaüstü ISO hazır: %s\n' "$output/noxos-live-desktop.iso"
