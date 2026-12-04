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

build_stage libndp libndp-1.9.tar.gz bash -ec '
    autoreconf -fi
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage curl curl-8.23.0.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static --with-openssl --with-ca-path=/etc/ssl/certs \
        --enable-threaded-resolver --without-libpsl
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libxml2 libxml2-2.15.4.tar.xz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --disable-static --without-python --with-history
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libxslt libxslt-1.1.45.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static --without-python
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# NetworkManager: kripto arka ucu `null` (802.1X sertifika işleme yok; kablosuz 802.1X iwd ile),
# polkit henüz yok (-Dpolkit=false), Wi-Fi arka ucu iwd.
build_stage networkmanager NetworkManager-1.50.0.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dcrypto=null -Dpolkit=false -Diwd=true -Dwext=false \
        -Dlibaudit=no -Dlibpsl=false -Dmodem_manager=false -Dnm_cloud_setup=false \
        -Dnmtui=false -Dovs=false -Dppp=false -Dselinux=false -Dqt=false -Dteamdctl=false \
        -Dbluez5_dun=false -Debpf=false -Dfirewalld_zone=false \
        -Dintrospection=false -Dvapi=false -Dtests=no -Ddocs=false -Dmore_logging=false \
        -Dsession_tracking=systemd -Dsession_tracking_consolekit=false \
        -Dsystemdsystemunitdir=/usr/lib/systemd/system \
        -Dconfig_dns_rc_manager_default=symlink
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# --- Ses grubu: alsa-lib, libsndfile, lua, pipewire, wireplumber ---
build_stage alsa-lib alsa-lib-1.2.14.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static --disable-python
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# libsndfile: harici codec kütüphaneleri (flac/ogg/vorbis/opus) henüz yok. 1.2.2 C23 ile derlenmez (bool/false),
# bu yüzden -std=gnu17.
build_stage libsndfile libsndfile-1.2.2.tar.xz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --disable-static --disable-external-libs --disable-mpeg
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# Lua 5.4: yalnızca statik kütüphane (-fPIC); WirePlumber komut dosyası motoru olarak kullanır.
build_stage lua lua-5.4.8.tar.gz bash -ec '
    make linux MYCFLAGS="-fPIC -DLUA_COMPAT_5_3"
    make install INSTALL_TOP="$NOXOS_STAGE/usr" INSTALL_MAN="$NOXOS_STAGE/usr/share/man/man1"
    mkdir -p "$NOXOS_STAGE/usr/lib/pkgconfig"
    cat > "$NOXOS_STAGE/usr/lib/pkgconfig/lua-5.4.pc" <<PC
prefix=/usr
libdir=\${prefix}/lib
includedir=\${prefix}/include
Name: Lua
Description: Lua scripting language
Version: 5.4.8
Libs: -L\${libdir} -llua -lm -ldl
Cflags: -I\${includedir}
PC
    ln -sf lua-5.4.pc "$NOXOS_STAGE/usr/lib/pkgconfig/lua.pc"
'

# PipeWire: BlueZ, kamera, JACK, PulseAudio köprüsü ve X11 yok; ALSA, udev ve systemd kullanıcı hizmetleri açık.
build_stage pipewire pipewire-1.4.9.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dexamples=disabled -Dtests=disabled -Ddocs=disabled -Dman=disabled \
        -Dsession-managers=[] -Dsystemd=enabled -Dsystemd-user-service=enabled \
        -Dsystemd-system-service=disabled -Dbluez5=disabled -Dgstreamer=disabled \
        -Dpipewire-alsa=enabled -Dpipewire-jack=disabled -Dpipewire-v4l2=disabled \
        -Dlibcamera=disabled -Dv4l2=disabled -Dvulkan=disabled -Dffmpeg=disabled \
        -Dlibpulse=disabled -Dsdl2=disabled -Dx11=disabled -Dx11-xfixes=disabled \
        -Dlibusb=disabled -Droc=disabled -Davahi=disabled -Decho-cancel-webrtc=disabled \
        -Dlv2=disabled -Dreadline=disabled -Dopus=disabled -Dlibmysofa=disabled \
        -Dflatpak=disabled -Dpw-cat=enabled -Dsndfile=enabled -Dudev=enabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage wireplumber wireplumber-0.5.12.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dsystem-lua=true -Dintrospection=disabled -Ddoc=disabled -Dtests=false \
        -Dsystemd=enabled -Dsystemd-user-service=true -Dsystemd-system-service=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

touch "$state/verified"
printf 'Faz 5 çekirdek paketleri kuruldu.\n'
