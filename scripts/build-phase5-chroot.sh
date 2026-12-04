#!/bin/bash
set -euo pipefail
export LC_ALL=C

state=/sources/.phase5
src=/sources/blfs
mkdir -p "$state/logs" "$state/files"

build_stage() {
    local name=$1
    local archive=$2
    shift 2
    if [[ -f $state/$name.done ]]; then
        printf '[ATLA] %s zaten kurulu.\n' "$name"
        return 0
    fi
    local work stage
    work=$(mktemp -d /tmp/noxos-p5.XXXXXXXX)
    stage=$(mktemp -d /tmp/noxos-p5-dest.XXXXXXXX)
    tar -xf "$src/$archive" -C "$work"
    local srcdir
    srcdir=$(find "$work" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    (
        cd "$srcdir"
        DESTDIR="$stage" NOXOS_STAGE="$stage" "$@"
    ) >"$state/logs/$name.log" 2>&1
    for compat in bin sbin lib; do
        if [[ -d $stage/$compat && ! -L $stage/$compat ]]; then
            mkdir -p "$stage/usr/$compat"
            cp -a "$stage/$compat/." "$stage/usr/$compat/"
            rm -rf "$stage/$compat"
        fi
    done
    if [[ -d $stage/lib64 && ! -L $stage/lib64 ]]; then
        mkdir -p "$stage/usr/lib"
        cp -a "$stage/lib64/." "$stage/usr/lib/"
        rm -rf "$stage/lib64"
    fi
    (
        cd "$stage"
        find . \( -type f -o -type l \) | sed 's|^\.||' | sort > "$state/files/$name.files"
    )
    cp -a --keep-directory-symlink "$stage/." /
    ldconfig || true
    rm -rf "$work" "$stage"
    touch "$state/$name.done"
    printf '[TAMAM] %s (%s dosya)\n' "$name" "$(wc -l < "$state/files/$name.files")"
}

build_stage sudo sudo-1.9.17p2.tar.gz bash -ec '
    ./configure --prefix=/usr --libexecdir=/usr/lib --with-secure-path --with-env-editor --docdir=/usr/share/doc/sudo-1.9.17p2 --with-passprompt="[sudo] %p için parola: "
    make
    make DESTDIR="$NOXOS_STAGE" install
    ln -sf libsudo_util.so.0.0.0 "$NOXOS_STAGE/usr/lib/sudo/libsudo_util.so.0" 2>/dev/null || true
'

build_stage libmnl libmnl-1.0.5.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libnfnetlink libnfnetlink-1.0.2.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libnftnl libnftnl-1.2.9.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage jansson jansson-2.14.1.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage nftables nftables-1.1.3.tar.xz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --with-json --with-cli=readline --disable-man-doc --disable-python
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libnetfilter_queue libnetfilter_queue-1.0.5.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage luajit luajit-b82d612fe6d4.tar.gz bash -ec '
    make PREFIX=/usr MULTILIB=lib
    make PREFIX=/usr MULTILIB=lib DESTDIR="$NOXOS_STAGE" install
    lj=$(find "$NOXOS_STAGE/usr/bin" -maxdepth 1 -name "luajit-2.1*" -printf "%f\n" | head -n 1)
    [ -n "$lj" ] && ln -sf "$lj" "$NOXOS_STAGE/usr/bin/luajit"
'

build_stage zapret2 zapret2-352dc2cafbf1.tar.gz bash -ec '
    make -C nfq2 systemd
    install -d -m 0755 "$NOXOS_STAGE/usr/bin" "$NOXOS_STAGE/usr/share/zapret2" "$NOXOS_STAGE/usr/share/zapret2/lua"
    install -m 0755 nfq2/nfqws2 "$NOXOS_STAGE/usr/bin/nfqws2"
    install -m 0644 lua/*.lua "$NOXOS_STAGE/usr/share/zapret2/lua/"
'

build_stage dosfstools dosfstools-4.2.tar.gz bash -ec '
    ./configure --prefix=/usr --enable-compat-symlinks --mandir=/usr/share/man --docdir=/usr/share/doc/dosfstools-4.2
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage exfatprogs exfatprogs-1.2.9.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage ntfs-3g ntfs-3g_ntfsprogs-2022.10.3.tgz bash -ec '
    ./configure --prefix=/usr --disable-static --with-fuse=internal --sbindir=/usr/sbin
    make
    make DESTDIR="$NOXOS_STAGE" install
    ln -sf ../bin/ntfs-3g "$NOXOS_STAGE/usr/sbin/mount.ntfs" 2>/dev/null || true
    ln -sf ntfs-3g "$NOXOS_STAGE/usr/bin/ntfs-3g.probe" 2>/dev/null || true
'

build_stage pcre2 pcre2-10.45.tar.bz2 bash -ec '
    ./configure --prefix=/usr --docdir=/usr/share/doc/pcre2-10.45 \
        --enable-unicode --enable-jit --enable-pcre2-16 --enable-pcre2-32 \
        --enable-pcre2grep-libz --enable-pcre2grep-libbz2 --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage glib glib-2.84.4.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dintrospection=disabled -Dman-pages=disabled -Dtests=false -Dglib_debug=disabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage ell ell-0.83.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage iwd iwd-3.12.tar.xz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
        --enable-external-ell --disable-manual-pages
    make
    make DESTDIR="$NOXOS_STAGE" install
'

touch "$state/verified"
printf 'Faz 5 çekirdek paketleri kuruldu.\n'
