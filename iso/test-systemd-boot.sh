#!/bin/bash
set -euo pipefail
export LC_ALL=C

[[ $# == 4 && $3 =~ ^[A-Za-z0-9._+-]+$ ]] || {
    printf 'Kullanım: test-systemd-boot.sh ROOTFS KERNEL KERNEL_SÜRÜMÜ ÇIKTI\n' >&2
    exit 1
}
rootfs=$(realpath -e -- "$1")
kernel=$(realpath -e -- "$2")
release=$3
output=$(realpath -m -- "$4")
[[ $rootfs != / && -x $rootfs/usr/lib/systemd/systemd && $output != "$rootfs" && $output != "$rootfs/"* ]] || {
    printf 'NoxOS systemd kökü ve dışında bir çıktı dizini gerekli.\n' >&2
    exit 1
}
source_dir=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
mkdir -p -- "$output"
work=$(mktemp -d -- "$output/.noxos-boot-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage=$work/rootfs
mkdir -p -- "$stage"
cp -a -- "$rootfs/." "$stage/"
units=$stage/etc/systemd/system
mkdir -p -- "$units/multi-user.target.wants" "$stage/usr/libexec"

cat > "$stage/usr/libexec/noxos-boot-test" <<'EOF'
#!/bin/sh
set -eu
[ "$(uname -r)" = "$1" ]
[ "$(cat /proc/1/comm)" = systemd ]
grep -Fxq ID=noxos /etc/os-release
mountpoint -q /run/noxos/live/media
test -d /sys/class
touch /noxos-overlay-test
printf '\nNOXOS_MACHINE_ID %s\n' "$(cat /etc/machine-id)" > /dev/ttyS0
printf '%s\n' NOXOS_SYSTEMD_LIVE_OK > /dev/ttyS0
systemctl poweroff --no-block
EOF
chmod 0755 "$stage/usr/libexec/noxos-boot-test"
cat > "$units/noxos-boot-test.service" <<EOF
[Unit]
Description=NoxOS live boot acceptance test
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/usr/libexec/noxos-boot-test $release
EOF
ln -s ../noxos-boot-test.service "$units/multi-user.target.wants/noxos-boot-test.service"

bash "$source_dir/build-initramfs.sh" "$stage" "$work/initramfs.img"
bash "$source_dir/build-iso.sh" "$stage" "$kernel" "$work/initramfs.img" "$output/noxos-systemd-test.iso"
(cd -- "$output" && sha256sum -c noxos-systemd-test.iso.sha256)
bash "$source_dir/check-qemu-live.sh" "$output/noxos-systemd-test.iso" "$output" NOXOS_SYSTEMD_LIVE_OK

bios_id=$(tr -d '\r' < "$output/bios.log" | sed -n 's/.*NOXOS_MACHINE_ID \([0-9a-f]\{32\}\).*/\1/p' | tail -n 1)
uefi_id=$(tr -d '\r' < "$output/uefi.log" | sed -n 's/.*NOXOS_MACHINE_ID \([0-9a-f]\{32\}\).*/\1/p' | tail -n 1)
[[ $bios_id =~ ^[0-9a-f]{32}$ && $uefi_id =~ ^[0-9a-f]{32}$ && $bios_id != "$uefi_id" ]]
printf 'Canlı oturumların makine kimlikleri ayrı üretildi.\n'
