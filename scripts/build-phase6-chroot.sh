#!/bin/bash
set -euo pipefail
export LC_ALL=C

state=/sources/.phase6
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


# =====================================================================================
# Faz 6, grup 1: RPM / DNF5 zinciri
# =====================================================================================

build_stage libarchive libarchive-3.8.1.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage sqlite sqlite-autoconf-3500400.tar.gz bash -ec '
    CPPFLAGS="-DSQLITE_ENABLE_COLUMN_METADATA=1 -DSQLITE_ENABLE_UNLOCK_NOTIFY=1 -DSQLITE_ENABLE_DBSTAT_VTAB=1 -DSQLITE_SECURE_DELETE=1" \
        ./configure --prefix=/usr --disable-static --enable-fts5
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# GnuPG zinciri: librepo depo imzalarını gpgme üzerinden, gpgme de gpg ile doğrular.
build_stage libgpg-error libgpg-error-1.55.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libassuan libassuan-3.0.2.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage npth npth-1.8.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libgcrypt libgcrypt-1.11.1.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libksba libksba-1.6.7.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# gnupg: anahtar sunucusu (dirmngr), akıllı kart, S/MIME ve LDAP yok; yerel anahtar halkası ve gpg-agent yeterli.
build_stage gnupg gnupg-2.4.8.tar.bz2 bash -ec '
    ./configure --prefix=/usr --localstatedir=/var --sysconfdir=/etc \
        --docdir=/usr/share/doc/gnupg-2.4.8 --disable-dirmngr --disable-gpgsm \
        --disable-scdaemon --disable-ldap --disable-wks-tools --disable-tpm2d \
        --disable-gnutls --disable-doc
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage gpgme gpgme-1.24.3.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static --disable-gpg-test --disable-gpgsm-test \
        --disable-g13-test --enable-languages=
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# rpm 4.19.1.1: 4.20 OpenPGP ayrıştırmasını yalnızca Sequoia'ya (Rust) bırakıyor; Sequoia olmadan imza
# kontrolü ve imzalama çalışmaz ("Unsupported OpenPGP signature"). 4.19 iç ayrıştırıcıyı hâlâ taşır.
# Crypto libgcrypt, veritabanı SQLite/NDB; Python, SELinux, audit, D-Bus, Sequoia ve NLS kapalı.
build_stage rpm rpm-4.19.1.1.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_INSTALL_SYSCONFDIR=/etc -DCMAKE_INSTALL_LOCALSTATEDIR=/var \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DENABLE_PYTHON=OFF -DENABLE_NLS=OFF -DENABLE_OPENMP=OFF -DENABLE_TESTSUITE=OFF \
        -DWITH_SELINUX=OFF -DWITH_DBUS=OFF -DWITH_AUDIT=OFF -DWITH_FAPOLICYD=OFF \
        -DWITH_SEQUOIA=OFF -DWITH_INTERNAL_OPENPGP=ON -DWITH_OPENSSL=OFF -DWITH_LIBDW=OFF
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage libsolv libsolv-0.7.41.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DENABLE_COMPLEX_DEPS=ON -DENABLE_COMPS=ON -DENABLE_RPMDB=ON \
        -DENABLE_RPMDB_BYRPMHEADER=ON -DENABLE_RPMDB_LIBRPM=ON -DENABLE_RPMMD=ON \
        -DENABLE_PUBKEY=ON -DENABLE_HELIXREPO=ON -DENABLE_APPDATA=ON \
        -DENABLE_ZSTD_COMPRESSION=ON -DENABLE_LZMA_COMPRESSION=ON -DENABLE_BZIP2_COMPRESSION=ON \
        -DWITH_LIBXML2=ON -DMULTI_SEMANTICS=ON -DUSE_VENDORDIRS=ON -DDISABLE_STATIC=ON
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage librepo librepo-1.22.1.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DENABLE_TESTS=OFF -DENABLE_DOCS=OFF -DENABLE_PYTHON=OFF -DWITH_ZCHUNK=OFF \
        -DENABLE_SELINUX=OFF -DUSE_GPGME=ON
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage fmt fmt-12.2.1.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DBUILD_SHARED_LIBS=ON -DFMT_TEST=OFF -DFMT_DOC=OFF
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage toml11 toml11-4.4.0.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DTOML11_BUILD_TESTS=OFF
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage createrepo_c createrepo_c-1.2.6.tar.gz bash -ec '
    # doc dizini koşulsuz Doxygen ister; belgeler derlenmez.
    sed -i "/^[[:space:]]*[Aa][Dd][Dd]_[Ss][Uu][Bb][Dd][Ii][Rr][Ee][Cc][Tt][Oo][Rr][Yy][[:space:]]*([[:space:]]*doc[[:space:]]*)/d" CMakeLists.txt
    grep -qi "add_subdirectory.*doc" CMakeLists.txt && exit 1
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DENABLE_PYTHON=OFF -DWITH_ZCHUNK=OFF -DWITH_LIBMODULEMD=OFF -DENABLE_DRPM=OFF \
        -DENABLE_BASHCOMP=OFF -DCREATEREPO_C_INSTALL_MANPAGES=OFF
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

# dnf5: yalnızca komut satırı. D-Bus arka plan hizmeti, Python/Perl/Ruby bağlayıcıları, kılavuz,
# testler, modülmd ve appstream/manifest eklentileri kapalı.
build_stage dnf5 dnf5-5.4.9.0.tar.gz bash -ec '
    # sdbus-c++ isteyen eklentiler (automatic, needs_restarting ...) derlenmez; sdbus-c++ sonraki iş.
    for dir in $(grep -l "include(sdbus_cpp)" dnf5-plugins/*/CMakeLists.txt); do
        name=$(basename "$(dirname "$dir")")
        echo "sdbus-c++ gerektiren eklenti atlandi: $name"
        sed -i "/add_subdirectory(\"$name\")/d" dnf5-plugins/CMakeLists.txt
    done
    ! grep -q "automatic_plugin" dnf5-plugins/CMakeLists.txt
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_INSTALL_SYSCONFDIR=/etc -DCMAKE_INSTALL_LOCALSTATEDIR=/var \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DWITH_DNF5DAEMON_CLIENT=OFF -DWITH_DNF5DAEMON_SERVER=OFF \
        -DWITH_PLUGIN_APPSTREAM=OFF -DWITH_PLUGIN_MANIFEST=OFF -DWITH_PLUGIN_RHSM_CONTAINER=OFF \
        -DWITH_PLUGIN_SYSTEMD_INHIBIT=OFF -DWITH_PYTHON_PLUGINS_LOADER=OFF \
        -DWITH_MODULEMD=OFF -DWITH_SYSTEMD=OFF -DWITH_HTML=OFF -DWITH_MAN=OFF \
        -DWITH_TRANSLATIONS=OFF -DWITH_TESTS=OFF -DWITH_PYTHON3=OFF -DWITH_PERL5=OFF \
        -DWITH_RUBY=OFF -DWITH_DNF5_OBSOLETES_DNF=OFF
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

touch "$state/verified"
printf 'Faz 6 DNF5 zinciri kuruldu.
'
