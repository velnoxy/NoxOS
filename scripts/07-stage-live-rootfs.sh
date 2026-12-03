#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 2 ]] || die 'Kullanım: 07-stage-live-rootfs.sh DERLEME_KÖKÜ CANLI_KÖK'
root=$(realpath -e -- "$1")
output=$(realpath -m -- "$2")
[[ $root != / && -f $root/.noxos-build-root && -f $root/sources/.final-system/verified ]] ||
    die 'Doğrulanmış NoxOS derleme kökü gerekli.'
[[ $output != "$root" && $output != "$root/"* && ! -e $output ]] || die 'Çıktı yeni ve derleme kökünün dışında olmalı.'
[[ -x $root/usr/lib/systemd/systemd && -s $root/etc/shadow ]] || die 'systemd veya hedef hesap dosyası eksik.'
scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")

exec 8< "$root/sources/.toolchain/lock"
exec 9< "$root/sources/.temporary-tools/lock"
flock -n 8 && flock -n 9 || die 'Derleme kökü kullanımda.'
for directory in dev proc sys run; do
    if mountpoint -q -- "$root/$directory"; then die "Çalışan bağ bulundu: $directory"; fi
done

parent=$(dirname -- "$output")
mkdir -p -- "$parent"
stage=$(mktemp -d -- "$parent/.noxos-rootfs.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
tar --numeric-owner --xattrs --acls --one-file-system \
    --exclude='./sources' --exclude='./tools' --exclude='./.noxos-build-root' \
    --exclude='./home/tester' --exclude='./root/*' --exclude='./tmp/*' \
    --exclude='./dev/*' --exclude='./proc/*' --exclude='./sys/*' --exclude='./run/*' \
    --exclude='./var/tmp/*' --exclude='./var/log/*' --exclude='./var/lib/systemd/random-seed' \
    --exclude='./etc/machine-id' --exclude='./var/lib/dbus/machine-id' --exclude='./etc/ssh/ssh_host_*' \
    -cf - -C "$root" . |
    tar --numeric-owner --xattrs --acls -xpf - -C "$stage"

ln -sfn ../lib/systemd/systemd "$stage/usr/sbin/init"
install -m 0644 "$scripts/../configs/etc/os-release" "$stage/usr/lib/os-release"
ln -sfn ../usr/lib/os-release "$stage/etc/os-release"
install -m 0644 /dev/null "$stage/etc/machine-id"
printf '%s\n' noxos > "$stage/etc/hostname"
printf '# Canlı kök initramfs tarafından bağlanır.\n' > "$stage/etc/fstab"
mkdir -p -- "$stage/etc/systemd/system"
ln -sfn /usr/lib/systemd/system/multi-user.target "$stage/etc/systemd/system/default.target"

awk -F: '$1 != "tester"' "$stage/etc/passwd" > "$stage/etc/passwd.new"
install -m 0644 "$stage/etc/passwd.new" "$stage/etc/passwd"
awk -F: '$1 != "tester"' "$stage/etc/group" > "$stage/etc/group.new"
install -m 0644 "$stage/etc/group.new" "$stage/etc/group"
awk -F: 'BEGIN {OFS=":"} $1 == "root" {$2="!"} $1 != "tester" {print}' "$stage/etc/shadow" > "$stage/etc/shadow.new"
install -m 0600 "$stage/etc/shadow.new" "$stage/etc/shadow"
rm -- "$stage/etc/"{passwd,group,shadow}.new
if [[ -f $stage/etc/gshadow ]]; then
    awk -F: '$1 != "tester"' "$stage/etc/gshadow" > "$stage/etc/gshadow.new"
    install -m 0600 "$stage/etc/gshadow.new" "$stage/etc/gshadow"
    rm -- "$stage/etc/gshadow.new"
fi

chmod 0755 -- "$stage"
mv -T -- "$stage" "$output"
printf 'Canlı kök hazır: %s\n' "$output"
