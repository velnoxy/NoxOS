#!/bin/bash
set -euo pipefail

[[ $EUID == 0 && -f /.noxos-build-root && -d /sources/.temporary-tools && -c /dev/null ]] || {
    printf 'Bu betik NoxOS derleme kökünün içinden çalıştırılmalı.\n' >&2
    exit 1
}

mkdir -p /{boot,home,mnt,opt,srv} /etc/{opt,sysconfig} /usr/lib/{firmware,locale} \
    /usr/local/{bin,include,lib,sbin,src} /usr/share/{dict,doc,info,locale,man,misc,terminfo,zoneinfo} \
    /var/{cache,lib,local,log,mail,opt,spool} /var/lib/hwclock /run/lock
install -d -m 0750 /root
install -d -m 1777 /tmp /var/tmp
[[ -e /etc/mtab ]] || ln -sfn /proc/self/mounts /etc/mtab
[[ -e /var/run ]] || ln -sfn /run /var/run
[[ -e /var/lock ]] || ln -sfn /run/lock /var/lock

if [[ ! -f /etc/passwd ]]; then
    printf '%s\n' 'root:x:0:0:root:/root:/bin/bash' \
        'nobody:x:65534:65534:Unprivileged User:/dev/null:/usr/bin/false' > /etc/passwd
fi
if [[ ! -f /etc/group ]]; then
    printf '%s\n' 'root:x:0:' 'tty:x:5:' 'utmp:x:13:' 'nogroup:x:65534:' > /etc/group
fi
if [[ ! -f /etc/hosts ]]; then
    printf '%s\n' '127.0.0.1 localhost noxos' '::1 localhost' > /etc/hosts
fi

state=/sources/.chroot-tools
mkdir -p "$state"

build_package() {
    local stage=$1 archive=$2
    tar -xf "/sources/$archive"
    cd "${archive%.tar.*}"
    case $stage in
        gettext)
            ./configure --disable-shared
            make
            install gettext-tools/src/{msgfmt,msgmerge,xgettext} /usr/bin/
            return
            ;;
        bison) ./configure --prefix=/usr --docdir=/usr/share/doc/bison-3.8.2 ;;
        perl)
            local perl_directory=/usr/lib/perl5/5.42
            sh Configure -des -D prefix=/usr -D vendorprefix=/usr -D useshrplib \
                -D "privlib=$perl_directory/core_perl" -D "archlib=$perl_directory/core_perl" \
                -D "sitelib=$perl_directory/site_perl" -D "sitearch=$perl_directory/site_perl" \
                -D "vendorlib=$perl_directory/vendor_perl" -D "vendorarch=$perl_directory/vendor_perl"
            ;;
        python) ./configure --prefix=/usr --enable-shared --without-ensurepip --without-static-libpython ;;
        texinfo) ./configure --prefix=/usr ;;
        util-linux)
            ./configure --libdir=/usr/lib --runstatedir=/run --disable-chfn-chsh --disable-login \
                --disable-nologin --disable-su --disable-setpriv --disable-runuser --disable-pylibmount \
                --disable-static --disable-liblastlog2 --without-python \
                ADJTIME_PATH=/var/lib/hwclock/adjtime --docdir=/usr/share/doc/util-linux-2.41.1
            ;;
        *) return 1 ;;
    esac
    make
    make install
}

while read -r stage archive executable; do
    if [[ ! -f $state/$stage.done ]]; then
        work=$(mktemp -d -- "$state/$stage.XXXXXXXX")
        printf 'Derleniyor: %s (günlük: %s/%s.log)\n' "$stage" "$state" "$stage"
        (
            cd -- "$work"
            build_package "$stage" "$archive"
            "$executable" --version
        ) < /dev/null > "$state/$stage.log" 2>&1
        date -u +%FT%TZ > "$state/$stage.done"
        rm -rf -- "$work"
    else
        "$executable" --version > "$state/$stage.verify.log"
    fi
    printf '[TAMAM] %s\n' "$stage"
done <<'EOF'
gettext gettext-0.26.tar.xz msgfmt
bison bison-3.8.2.tar.xz bison
perl perl-5.42.0.tar.xz perl
python Python-3.13.7.tar.xz python3
texinfo texinfo-7.2.tar.xz makeinfo
util-linux util-linux-2.41.1.tar.xz findmnt
EOF

printf 'int main(void) { return 0; }\n' > "$state/probe.c"
cc "$state/probe.c" -o "$state/probe"
"$state/probe"
python3 -c 'import os, pty; master, slave = pty.openpty(); os.close(master); os.close(slave)'
date -u +%FT%TZ > "$state/verified"
printf 'Chroot içinde yerel derleme, çalışma ve PTY doğrulandı.\n'
