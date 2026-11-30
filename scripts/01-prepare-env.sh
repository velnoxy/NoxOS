#!/bin/bash
set -euo pipefail

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $(uname -sm) == 'Linux x86_64' ]] || die 'Linux x86_64 gerekli.'
[[ $# -ge 2 && $2 == /* ]] || die 'Kullanım: init /hedef kullanıcı | shell /hedef [komut ...]'
mode=$1
root=$(realpath -m -- "$2")
shift 2
[[ $root != / && $root != *[[:space:]:]* ]] || die 'Derleme kökü / olamaz veya boşluk ya da iki nokta içeremez.'
marker=$root/.noxos-build-root
umask 022

case $mode in
    init)
        [[ $EUID == 0 && $# == 1 ]] || die 'init, bakımı yapacak kullanıcıyla birlikte root olarak çalıştırılmalı.'
        uid=$(id -u -- "$1")
        gid=$(id -g -- "$1")
        [[ $uid != 0 ]] || die 'Derleme için ayrıcalıksız bir kullanıcı gerekli.'
        parent=$root
        while [[ ! -d $parent ]]; do parent=$(dirname -- "$parent"); done
        case $(stat -f -c %T -- "$parent") in
            9p|drvfs|fuseblk|msdos|ntfs|exfat) die 'Derleme kökü Linux dosya sisteminde olmalı.' ;;
        esac
        mkdir -p -- "$root"
        if [[ ! -f $marker || -L $marker ]]; then
            [[ -z $(find "$root" -mindepth 1 -maxdepth 1 ! -name lost+found -print -quit) ]] ||
                die 'Yeni derleme için boş bir hedef gerekli.'
            printf '%s\n' "$uid" > "$marker"
        fi
        [[ $(<"$marker") == "$uid" ]] || die 'Bu kök başka bir derleme kullanıcısına ait.'

        directories=(etc var usr usr/bin usr/lib usr/sbin lib64 sources tools)
        for name in "${directories[@]}"; do
            [[ ! -L $root/$name ]] || die "Beklenmedik sembolik bağ: $root/$name"
            [[ ! -e $root/$name || -d $root/$name ]] || die "Dizin bekleniyor: $root/$name"
        done
        for name in bin lib sbin; do
            if [[ -e $root/$name || -L $root/$name ]]; then
                [[ -L $root/$name && $(readlink -- "$root/$name") == "usr/$name" ]] ||
                    die "Beklenen bağlantı: $root/$name → usr/$name"
            fi
        done
        for name in "${directories[@]}"; do
            mkdir -p -- "$root/$name"
            chown --no-dereference -- "$uid:$gid" "$root/$name"
        done
        for name in bin lib sbin; do
            [[ -L $root/$name ]] || ln -s -- "usr/$name" "$root/$name"
        done
        printf 'NoxOS derleme kökü hazır: %s\n' "$root"
        ;;
    shell)
        [[ $EUID != 0 && -f $marker && ! -L $marker && $(<"$marker") == "$EUID" ]] ||
            die 'Derleme kökünü init ile hazırlayın ve derleme kullanıcısıyla çalıştırın.'
        [[ -w $root/tools && -w $root/sources ]] || die 'Derleme dizinleri yazılabilir olmalı.'
        if [[ $# == 0 ]]; then set -- /bin/bash --noprofile --norc +h; fi
        exec env -i HOME="$HOME" TERM="${TERM:-dumb}" NOXOS="$root" LFS="$root" \
            NOXOS_TGT=x86_64-noxos-linux-gnu LFS_TGT=x86_64-noxos-linux-gnu \
            LC_ALL=POSIX CONFIG_SITE="$root/usr/share/config.site" PATH="$root/tools/bin:/usr/bin:/bin" \
            MAKEFLAGS="-j$(nproc)" "$@"
        ;;
    *) die "Bilinmeyen işlem: $mode" ;;
esac
