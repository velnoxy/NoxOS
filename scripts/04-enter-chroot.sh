#!/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# -ge 1 && $1 == /* ]] ||
    die 'Kullanım: 04-enter-chroot.sh /derleme-kökü [--build-tools | --build-final TARİFLER | komut ...]'
root=$(realpath -e -- "$1")
shift
[[ $root != / && -f $root/.noxos-build-root && ! -L $root/.noxos-build-root ]] || die 'Hazırlanmış derleme kökü gerekli.'
[[ $(<"$root/.noxos-build-root") =~ ^[1-9][0-9]*$ ]] || die 'Derleme kullanıcısının kimliği geçersiz.'

for stage in .toolchain/libstdcxx-pass1 .temporary-tools/gcc-pass2; do
    [[ -f $root/sources/$stage.done ]] || die "Önce $stage aşamasını tamamlayın."
done
for state in .toolchain .temporary-tools; do
    [[ -f $root/sources/$state/lock && ! -L $root/sources/$state/lock ]] || die 'Derleme kilidi eksik.'
done
exec 8< "$root/sources/.toolchain/lock"
exec 9< "$root/sources/.temporary-tools/lock"
flock -n 8 && flock -n 9 || die 'Çapraz derleme hâlâ çalışıyor.'

scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
if [[ ${1:-} == --build-tools ]]; then
    [[ $# == 1 ]] || die '--build-tools başka komutlarla birlikte kullanılamaz.'
    python3 -B "$scripts/verify-sources.py" --verify-dir "$root/sources"
    install -m 0644 "$scripts/build-chroot-tools.sh" "$root/sources/.build-chroot-tools.sh"
    set -- /bin/bash /sources/.build-chroot-tools.sh
elif [[ ${1:-} == --build-final ]]; then
    [[ $# == 2 ]] || die '--build-final için tarif dizini gerekli.'
    [[ -f $root/sources/.chroot-tools/verified ]] || die 'Önce chroot geçici araçlarının doğrulamasını tamamlayın.'
    recipes=$(realpath -e -- "$2")
    order=$scripts/../sources/lfs-12.4-systemd/final-system-order.txt
    cmp -s -- "$order" "$recipes/order.txt" || die 'Bölüm 8 derleme sırası değişmiş.'
    (cd -- "$recipes" && sha256sum --check --strict --quiet SHA256SUMS)
    python3 -B "$scripts/verify-sources.py" --verify-dir "$root/sources"
    target_recipes=$root/sources/.final-recipes
    install -d -m 0755 "$target_recipes"
    while read -r stage _; do
        install -m 0644 "$recipes/$stage.sh" "$target_recipes/$stage.sh"
    done < "$order"
    for file in order.txt revisions.txt passwd group SHA256SUMS; do
        install -m 0644 "$recipes/$file" "$target_recipes/$file"
    done
    install -m 0644 "$scripts/build-final-system.sh" "$root/sources/.build-final-system.sh"
    set -- /bin/bash /sources/.build-final-system.sh
elif [[ $# == 0 ]]; then
    set -- /bin/bash --noprofile --norc
fi

for directory in dev proc sys run; do
    [[ ! -L $root/$directory ]] || die "Bağlama noktası sembolik bağ: $directory"
    mkdir -p -- "$root/$directory"
    if mountpoint -q -- "$root/$directory"; then die "Bağlama noktası kullanımda: $directory"; fi
done

exec unshare --mount --pid --fork --kill-child --propagation private -- bash -euc '
    root=$1
    shift
    mount -t tmpfs -o mode=0755,nosuid tmpfs "$root/dev"
    mkdir -m 0755 "$root/dev/pts" "$root/dev/shm"
    mknod -m 666 "$root/dev/null" c 1 3
    mknod -m 666 "$root/dev/zero" c 1 5
    mknod -m 666 "$root/dev/full" c 1 7
    mknod -m 666 "$root/dev/random" c 1 8
    mknod -m 666 "$root/dev/urandom" c 1 9
    mknod -m 666 "$root/dev/tty" c 5 0
    ln -s pts/ptmx "$root/dev/ptmx"
    ln -s /proc/self/fd "$root/dev/fd"
    mount -t devpts -o newinstance,gid=5,mode=0620,ptmxmode=0666 devpts "$root/dev/pts"
    mount -t tmpfs -o mode=1777,nosuid,nodev tmpfs "$root/dev/shm"
    mount -t proc -o nosuid,nodev,noexec proc "$root/proc"
    mount -t sysfs -o ro,nosuid,nodev,noexec sysfs "$root/sys"
    mount -t tmpfs -o mode=0755,nosuid,nodev tmpfs "$root/run"
    # Hedefin /etc/resolv.conf dosyası systemd-resolved bağlantısıdır ve boş /run içinde boşa düşer;
    # derleme sırasında ağ gerektiren araçlar (Rust stage0, cargo) için host DNS ayarı geçici olarak
    # bu tmpfs içine konur. Hedef kök değişmez.
    if [ -r /etc/resolv.conf ]; then
        mkdir -p "$root/run/systemd/resolve"
        cp -L /etc/resolv.conf "$root/run/systemd/resolve/stub-resolv.conf"
        cp -L /etc/resolv.conf "$root/run/systemd/resolve/resolv.conf"
    fi
    exec chroot "$root" /usr/bin/env -i HOME=/root TERM="${TERM:-dumb}" LC_ALL=C \
        PATH=/usr/bin:/usr/sbin MAKEFLAGS="-j$(nproc)" "$@"
' noxos-chroot "$root" "$@"
