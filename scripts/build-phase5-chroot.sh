#!/bin/bash
set -euo pipefail
export LC_ALL=C

state=/sources/.phase5
src=/sources/blfs
mkdir -p "$state/logs" "$state/files"
# Başarısız aşamalar geçici dizinlerini bırakır (set -e silmeden çıkar); aynı anda tek derleme
# çalıştığı için önceki çalıştırmanın artıkları burada temizlenir (LLVM/Rust denemeleri GB'larca yer tutar).
rm -rf /tmp/noxos-p5.* /tmp/noxos-p5-dest.*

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
    local srcdir
    if [[ $archive == - ]]; then
        srcdir=$work
    else
        tar -xf "$src/$archive" -C "$work"
        srcdir=$(find "$work" -mindepth 1 -maxdepth 1 -type d | head -n 1)
    fi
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
    if [[ ! -s $state/files/$name.files ]]; then
        printf '[HATA] %s: sahneye hiç dosya kurulmadı.\n' "$name" >&2
        return 1
    fi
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

# =====================================================================================
# Faz 5 geri kalanı: CMake ve yardımcı kütüphaneler, PAM zinciri, polkit, disk/güç/ağ
# araçları, şifreleme, güvenlik duvarı, donanım yazılımı ve önyükleme araçları.
# =====================================================================================

build_stage cmake cmake-4.0.3.tar.gz bash -ec '
    ./bootstrap --prefix=/usr --parallel="$(nproc)" --no-system-libs \
        --mandir=/share/man --docdir=/share/doc/cmake-4.0.3
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage json-c json-c-0.18.tar.gz bash -ec '
    mkdir build
    cd build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DBUILD_STATIC_LIBS=OFF \n        -DCMAKE_POLICY_VERSION_MINIMUM=3.5
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage popt popt-1.19.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libaio libaio-0.3.113.tar.gz bash -ec '
    sed -i "/install.*libaio.a/s/^/#/" src/Makefile
    make
    make DESTDIR="$NOXOS_STAGE" prefix=/usr install
'

build_stage lvm2 LVM2.2.03.32.tgz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
        --enable-cmdlib --enable-pkgconfig --enable-udev_sync \
        --with-udevdir=/usr/lib/udev/rules.d \
        --with-systemdsystemunitdir=/usr/lib/systemd/system
    make
    make DESTDIR="$NOXOS_STAGE" install
    make DESTDIR="$NOXOS_STAGE" install_systemd_units || true
'

build_stage cryptsetup cryptsetup-2.7.5.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-ssh-token --disable-asciidoc --disable-static \
        --with-crypto_backend=openssl --disable-selinux
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libpng libpng-1.6.50.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libdrm libdrm-2.4.125.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dudev=true -Dvalgrind=disabled -Dtests=false -Dman-pages=disabled \
        -Dintel=disabled -Dcairo-tests=disabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage freetype freetype-2.13.3.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static --with-harfbuzz=no --with-brotli=no
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libevdev libevdev-1.13.4.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release -Ddocumentation=disabled -Dtests=disabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage xkeyboard-config xkeyboard-config-2.44.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage libxkbcommon libxkbcommon-1.10.0.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release -Denable-docs=false         -Denable-wayland=false -Denable-x11=false -Denable-xkbregistry=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage plymouth plymouth-24.004.60.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dpango=disabled -Dgtk=disabled -Ddocs=false -Dtracing=false \
        -Dsystemd-integration=true -Dudev=enabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage efivar efivar-39.tar.gz bash -ec '
    sed -i "s/-Werror//" Make.defaults gcc.specs 2>/dev/null || true
    # Kılavuz sayfaları mandoc ister; yalnızca src dizini derlenir.
    make SUBDIRS=src ERRORS= CFLAGS="-O2 -std=gnu17 -Wno-error" libdir=/usr/lib prefix=/usr
    make SUBDIRS=src DESTDIR="$NOXOS_STAGE" prefix=/usr libdir=/usr/lib install
'

build_stage efibootmgr efibootmgr-18.tar.gz bash -ec '
    sed -i "s/-Werror//" Make.defaults 2>/dev/null || true
    make EFIDIR=noxos EFI_LOADER=shimx64.efi CFLAGS="-O2 -std=gnu17 -Wno-error"
    make DESTDIR="$NOXOS_STAGE" prefix=/usr EFIDIR=noxos install
'

# shim: imzasız derleme; Secure Boot için kendi anahtarımızla imzalanıp (ya da dağıtım shim'i
# ile) Faz 9'da kullanılacak. Yalnızca ikili dosyalar /usr/share/shim altına kurulur.
build_stage shim shim-16.1.tar.bz2 bash -ec '
    make ARCH=x86_64 EFIDIR=noxos CFLAGS_EXTRA="-Wno-error" ENABLE_HTTPBOOT=0 || \
        make ARCH=x86_64 EFIDIR=noxos
    mkdir -p "$NOXOS_STAGE/usr/share/shim"
    for f in shimx64.efi mmx64.efi fbx64.efi; do
        [ -f "$f" ] && install -m 0644 "$f" "$NOXOS_STAGE/usr/share/shim/$f"
    done
    [ -f "$NOXOS_STAGE/usr/share/shim/shimx64.efi" ]
'

build_stage git git-2.50.1.tar.xz bash -ec '
    ./configure --prefix=/usr --with-gitconfig=/etc/gitconfig --with-python=python3
    make NO_TCLTK=YesPlease NO_GETTEXT=YesPlease
    make NO_TCLTK=YesPlease NO_GETTEXT=YesPlease DESTDIR="$NOXOS_STAGE" install
'

# CA sertifikaları: Mozilla paketi (curl.se). /etc/ssl/certs altına tek tek dosya + özet bağlantıları.
build_stage ca-certificates - bash -ec '
    bundle=/sources/blfs/cacert-2026-12-04.pem
    certs="$NOXOS_STAGE/etc/ssl/certs"
    mkdir -p "$certs"
    install -m 0644 "$bundle" "$certs/ca-certificates.crt"
    awk -v dir="$certs" "/-----BEGIN CERTIFICATE-----/{n++; f=sprintf(\"%s/mozilla-%04d.pem\", dir, n)} f{print > f} /-----END CERTIFICATE-----/{close(f); f=\"\"}" "$bundle"
    openssl rehash "$certs"
    ln -sf certs/ca-certificates.crt "$NOXOS_STAGE/etc/ssl/cert.pem"
    [ "$(ls "$certs"/mozilla-*.pem | wc -l)" -gt 100 ]
'

build_stage bluez bluez-5.83.tar.xz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
        --disable-manpages --disable-obex --disable-mesh --disable-midi --disable-static \
        --with-systemdsystemunitdir=/usr/lib/systemd/system \
        --with-systemduserunitdir=/usr/lib/systemd/user
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage brightnessctl brightnessctl-0.5.1.tar.gz bash -ec '
    make
    make DESTDIR="$NOXOS_STAGE" PREFIX=/usr install
'

# ---- PAM zinciri: linux-pam -> shadow (PAM'lı) -> systemd (PAM'lı) -> yapılandırma -> polkit ----
build_stage linux-pam Linux-PAM-1.7.1.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release -Dsecuredir=/usr/lib/security \
        -Ddocs=disabled -Di18n=disabled -Dnis=disabled -Daudit=disabled -Dselinux=disabled \
        -Deconf=disabled -Dopenssl=disabled -Dlogind=disabled -Dexamples=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
    chmod 4755 "$NOXOS_STAGE/usr/sbin/unix_chkpwd"
'

build_stage pam-config - bash -ec '
    d="$NOXOS_STAGE/etc/pam.d"
    mkdir -p "$d"
    cat > "$d/other" <<PAM
auth     required       pam_deny.so
account  required       pam_deny.so
password required       pam_deny.so
session  required       pam_deny.so
PAM
    cat > "$d/system-account" <<PAM
account  required       pam_unix.so
PAM
    cat > "$d/system-auth" <<PAM
auth     required       pam_unix.so
PAM
    cat > "$d/system-session" <<PAM
session  required       pam_unix.so
session  required       pam_loginuid.so
session  optional       pam_systemd.so
PAM
    cat > "$d/system-password" <<PAM
password required       pam_unix.so       yescrypt shadow try_first_pass
PAM
    cat > "$d/login" <<PAM
auth      optional    pam_faildelay.so  delay=3000000
auth      requisite   pam_nologin.so
auth      include     system-auth
account   required    pam_access.so
account   include     system-account
session   required    pam_env.so
session   required    pam_limits.so
session   optional    pam_mail.so       dir=/var/mail standard
session   optional    pam_motd.so
session   include     system-session
password  include     system-password
PAM
    cat > "$d/su" <<PAM
auth      sufficient  pam_rootok.so
auth      include     system-auth
account   include     system-account
session   include     system-session
PAM
    cat > "$d/passwd" <<PAM
password  include     system-password
PAM
    for f in chage chfn chgpasswd chpasswd chsh groupadd groupdel groupmems groupmod newusers useradd userdel usermod; do
        cat > "$d/$f" <<PAM
auth      sufficient  pam_rootok.so
auth      required    pam_unix.so
account   required    pam_unix.so
session   required    pam_unix.so
password  required    pam_permit.so
PAM
    done
    cat > "$d/polkit-1" <<PAM
auth      include     system-auth
account   include     system-account
password  include     system-password
session   include     system-session
PAM
'

build_stage shadow-pam ../shadow-4.18.0.tar.xz bash -ec '
    sed -i "s/groups\$(EXEEXT) //" src/Makefile.in
    find man -name Makefile.in -exec sed -i "s/groups\.1 / /" {} \;
    find man -name Makefile.in -exec sed -i "s/getspnam\.3 / /" {} \;
    find man -name Makefile.in -exec sed -i "s/passwd\.5 / /" {} \;
    sed -e "s:#ENCRYPT_METHOD DES:ENCRYPT_METHOD YESCRYPT:" \
        -e "s:/var/spool/mail:/var/mail:" \
        -e "/PATH=/{s@/sbin:@@;s@/bin:@@}" \
        -i etc/login.defs
    touch /usr/bin/passwd
    ./configure --sysconfdir=/etc --disable-static --with-{b,yes}crypt --without-libbsd \
        --with-group-name-max-length=32 --with-libpam
    make
    make -j1 exec_prefix=/usr DESTDIR="$NOXOS_STAGE" install
    make -C man DESTDIR="$NOXOS_STAGE" install-man
    # Var olan hesap ve oturum ayarlarını ezme.
    rm -f "$NOXOS_STAGE/etc/login.defs" "$NOXOS_STAGE/etc/default/useradd"
    # shadow kendi örnek PAM dosyalarını kurar (pam_securetty, pam_selinux, pam_wheel); pam-config aşamasındaki
    # yapılandırma geçerli kalmalı.
    rm -rf "$NOXOS_STAGE/etc/pam.d"
    grep -q pam_unix.so /etc/pam.d/system-auth 2>/dev/null || true
'

build_stage systemd-pam ../systemd-257.8.tar.gz bash -ec '
    sed -e "s/GROUP=\"render\"/GROUP=\"video\"/" -e "s/GROUP=\"sgx\", //" \
        -i rules.d/50-udev-default.rules.in
    mkdir -p build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -D default-dnssec=no -D firstboot=false -D install-tests=false -D ldconfig=false \
        -D sysusers=false -D rpmmacrosdir=no -D homed=disabled -D userdb=false -D man=disabled \
        -D mode=release -D pam=enabled -D pamconfdir=/etc/pam.d -D dev-kvm-mode=0660 \
        -D nobody-group=nogroup -D sysupdate=disabled -D ukify=disabled \
        -D docdir=/usr/share/doc/systemd-257.8
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage duktape duktape-2.7.0.tar.xz bash -ec '
    sed -i "s/-Os/-O2/" Makefile.sharedlibrary
    make -f Makefile.sharedlibrary INSTALL_PREFIX=/usr
    # build_stage DESTDIR dışa aktarır; INSTALL_PREFIX zaten sahneyi gösterdiği için DESTDIR kaldırılır.
    unset DESTDIR
    make -f Makefile.sharedlibrary INSTALL_PREFIX="$NOXOS_STAGE/usr" install
    sed -i "s|$NOXOS_STAGE||g" "$NOXOS_STAGE/usr/lib/pkgconfig/duktape.pc"
'

build_stage polkit polkit-126.tar.gz bash -ec '
    getent group polkitd >/dev/null || groupadd -fg 27 polkitd
    getent passwd polkitd >/dev/null || useradd -c "PolicyKit Daemon Owner" -d /etc/polkit-1 \
        -u 27 -g polkitd -s /usr/bin/false polkitd
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dman=false -Dsession_tracking=logind -Dtests=false \
        -Dauthfw=pam -Dintrospection=false -Dgtk_doc=false \
        -Dsystemdsystemunitdir=/usr/lib/systemd/system -Dpam_module_dir=/usr/lib/security
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# ---- polkit'e bağlı: disk, güç, ağ ----
build_stage libgudev libgudev-238.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dtests=disabled -Dintrospection=disabled -Dvapi=disabled -Dgtk_doc=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage libatasmart libatasmart-0.19.tar.xz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libbytesize libbytesize-2.11.tar.gz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --without-python3 --without-tools
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage keyutils keyutils-1.6.3.tar.gz bash -ec '
    make CFLAGS="-O2 -std=gnu17" NO_ARLIB=1 LIBDIR=/usr/lib USRLIBDIR=/usr/lib \
        BINDIR=/usr/bin SBINDIR=/usr/sbin
    # Makefile DESTDIR değişkenini kendisi atadığı için ortam değişkeni yetmez; komut satırından ver.
    make DESTDIR="$NOXOS_STAGE" NO_ARLIB=1 LIBDIR=/usr/lib USRLIBDIR=/usr/lib \
        BINDIR=/usr/bin SBINDIR=/usr/sbin install
'

build_stage libnvme libnvme-1.14.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dpython=disabled -Dlibdbus=disabled -Ddocs=false -Dtests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage libblockdev libblockdev-3.3.1.tar.gz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --sysconfdir=/etc \
        --without-gi --without-python3 --without-lvm --without-lvm_dbus --without-btrfs \
        --without-nvdimm --without-escrow --without-tools --without-smart \
        --without-smartmontools --without-s390
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage udisks2 udisks-2.10.1.tar.bz2 bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
        --disable-static --disable-gtk-doc --disable-man --disable-introspection \
        --disable-lvm2 --disable-lsm --disable-btrfs --disable-iscsi --disable-zram \
        --disable-bcache --disable-vdo --disable-smart --disable-fhs-media \
        --with-systemdsystemunitdir=/usr/lib/systemd/system
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage upower upower-v1.90.9.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dman=false -Dgtk-doc=false -Dintrospection=disabled -Didevice=disabled \
        -Dsystemdsystemunitdir=/usr/lib/systemd/system -Dzshcompletiondir=no
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage power-profiles-daemon power-profiles-daemon-0.30.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dgtk_doc=false -Dtests=false -Dpylint=disabled -Dmanpage=disabled -Dbashcomp=disabled \
        -Dzshcomp= -Dsystemdsystemunitdir=/usr/lib/systemd/system
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# NetworkManager: polkit açık yeniden derleme (önceki crypto=null sürümünün üstüne kurulur).
build_stage networkmanager-polkit NetworkManager-1.50.0.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dcrypto=null -Dpolkit=true -Diwd=true -Dwext=false \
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

# ---- firewalld ve Python bağlayıcıları ----
build_stage gobject-introspection gobject-introspection-1.84.0.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release -Dcairo=disabled -Dgtk_doc=false \
        -Ddoctool=disabled -Dtests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# glib'i introspection açık yeniden derle (typelib dosyaları için); öncekinin üstüne kurulur.
build_stage glib-gir glib-2.84.4.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dintrospection=enabled -Dman-pages=disabled -Dtests=false -Dglib_debug=disabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage pygobject pygobject-3.52.3.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release -Dpycairo=disabled -Dtests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage dbus-python dbus-python-1.4.0.tar.xz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage python-nftables nftables-1.1.3.tar.xz bash -ec '
    cd py
    pip3 install --no-build-isolation --no-deps --no-index --root="$NOXOS_STAGE" --prefix=/usr .
'

build_stage firewalld firewalld-2.3.1.tar.bz2 bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-docs \
        --with-systemd-unitdir=/usr/lib/systemd/system --without-ipset --without-ebtables \
        --without-iptables
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# ---- Donanım yazılımı ve mikrokod ----
# linux-firmware: tamamı yerine Wi-Fi, Bluetooth, Intel/AMD GPU ve mikrokod alt kümesi kurulur.
build_stage linux-firmware linux-firmware-20261124.tar.xz bash -ec '
    shopt -s nullglob
    fw="$NOXOS_STAGE/usr/lib/firmware"
    mkdir -p "$fw" "$NOXOS_STAGE/usr/share/licenses/linux-firmware"
    for item in ath9k_htc ath10k ath11k ath12k rtw88 rtw89 rtlwifi rtl_bt rtl_nic                 mediatek brcm cypress qca amdgpu i915 amd-ucode intel/iwlwifi intel/ibt-*; do
        [ -e "$item" ] || continue
        cp -a --parents "$item" "$fw"/
    done
    cp -a WHENCE LICENCE.* LICENSE.* "$NOXOS_STAGE/usr/share/licenses/linux-firmware/" 2>/dev/null || true
    [ -d "$fw/intel/iwlwifi" ]
    [ -d "$fw/amd-ucode" ]
'

build_stage wireless-regdb wireless-regdb-2026.09.03.tar.xz bash -ec '
    install -Dm644 regulatory.db regulatory.db.p7s -t "$NOXOS_STAGE/usr/lib/firmware"
'

build_stage intel-ucode microcode-20250512.tar.gz bash -ec '
    mkdir -p "$NOXOS_STAGE/usr/lib/firmware/intel-ucode" "$NOXOS_STAGE/usr/share/licenses/intel-ucode"
    cp -a intel-ucode/* "$NOXOS_STAGE/usr/lib/firmware/intel-ucode/"
    cp -a license "$NOXOS_STAGE/usr/share/licenses/intel-ucode/" 2>/dev/null || true
'

touch "$state/verified"
printf 'Faz 5 çekirdek paketleri kuruldu.\n'
