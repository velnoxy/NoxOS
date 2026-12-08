#!/bin/bash
set -euo pipefail
export LC_ALL=C

state=/sources/.phase6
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


# =====================================================================================
# Faz 6, grup 0: LLVM, Rust ve Go araç zincirleri (rpm-sequoia, podman ve Faz 7 için)
# =====================================================================================

# LLVM: yalnızca LLVM (clang yok); X86 ve AMDGPU hedefleri (Mesa için), paylaşımlı kütüphane.
build_stage llvm llvm-project-23.1.7.src.tar.xz bash -ec '
    # Ağır C++ dosyaları derleyici başına ~1,5 GB bellek ister: iş sayısı belleğe göre sınırlanır.
    jobs=$(awk -v n="$(nproc)" "/MemTotal/ { j = int(\$2 / 1572864); if (j < 1) j = 1; if (j > n) j = n; print j }" /proc/meminfo)
    echo "LLVM paralel iş: $jobs"
    mkdir nox-build
    cd nox-build
    cmake ../llvm -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DLLVM_TARGETS_TO_BUILD="X86;AMDGPU" \
        -DLLVM_BUILD_LLVM_DYLIB=ON -DLLVM_LINK_LLVM_DYLIB=ON -DLLVM_ENABLE_RTTI=ON \
        -DLLVM_ENABLE_FFI=ON -DLLVM_INSTALL_UTILS=ON -DLLVM_ENABLE_ZLIB=ON -DLLVM_ENABLE_ZSTD=ON \
        -DLLVM_INCLUDE_TESTS=OFF -DLLVM_BUILD_TESTS=OFF -DLLVM_INCLUDE_BENCHMARKS=OFF \
        -DLLVM_INCLUDE_EXAMPLES=OFF -DLLVM_INCLUDE_DOCS=OFF -DLLVM_ENABLE_ASSERTIONS=OFF \
        -DLLVM_HOST_TRIPLE=x86_64-pc-linux-gnu \
        -DLLVM_PARALLEL_COMPILE_JOBS="$jobs" -DLLVM_PARALLEL_LINK_JOBS=1
    ninja -j"$jobs"
    DESTDIR="$NOXOS_STAGE" ninja install
'

# Clang: kurulu LLVM'e karşı bağımsız derlenir. bindgen kullanan Rust paketleri (rpm-sequoia ->
# openssl-sys) libclang ister; Faz 7'de Mesa da Clang kullanır.
build_stage clang llvm-project-23.1.7.src.tar.xz bash -ec '
    jobs=$(awk -v n="$(nproc)" "/MemTotal/ { j = int(\$2 / 1572864); if (j < 1) j = 1; if (j > n) j = n; print j }" /proc/meminfo)
    echo "Clang paralel iş: $jobs"
    mkdir nox-build-clang
    cd nox-build-clang
    cmake ../clang -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DLLVM_DIR=/usr/lib/cmake/llvm \
        -DLLVM_LINK_LLVM_DYLIB=ON -DCLANG_LINK_CLANG_DYLIB=ON -DCLANG_PLUGIN_SUPPORT=ON \
        -DCLANG_INCLUDE_TESTS=OFF -DCLANG_INCLUDE_DOCS=OFF -DLLVM_INCLUDE_TESTS=OFF \
        -DLLVM_PARALLEL_COMPILE_JOBS="$jobs" -DLLVM_PARALLEL_LINK_JOBS=1
    ninja -j"$jobs"
    DESTDIR="$NOXOS_STAGE" ninja install
    ls "$NOXOS_STAGE"/usr/lib/libclang.so*
'

# Rust: sistem LLVM kullanılır; ilk aşama derleyicisi (stage0) static.rust-lang.org adresinden
# indirilir (chroot DNS ayarı 04-enter-chroot.sh). Bağımlı crate kaynakları arşivin içinde.
build_stage rust rustc-1.100.1-src.tar.xz bash -ec '
    jobs=$(awk -v n="$(nproc)" "/MemTotal/ { j = int(\$2 / 1572864); if (j < 1) j = 1; if (j > n) j = n; print j }" /proc/meminfo)
    echo "Rust paralel iş: $jobs"
    cat > bootstrap.toml <<TOML
change-id = "ignore"

[llvm]
link-shared = true

[build]
jobs = $jobs
description = "NoxOS"
docs = false
extended = true
tools = ["cargo", "clippy", "rustfmt", "src"]
locked-deps = true
vendor = true

[install]
prefix = "/usr"
docdir = "share/doc/rustc-1.100.1"

[rust]
channel = "stable"

[target.x86_64-unknown-linux-gnu]
llvm-config = "/usr/bin/llvm-config"
TOML
    export CARGO_HOME="$PWD/.cargo-home"
    python3 x.py build
    DESTDIR="$NOXOS_STAGE" python3 x.py install
    rm -f "$NOXOS_STAGE/usr/lib/rustlib/install.log" "$NOXOS_STAGE/usr/lib/rustlib/uninstall.sh"
    "$NOXOS_STAGE/usr/bin/rustc" --version
'

# Go: resmi go1.26.11 ikili dağıtımıyla (özeti go.dev ile doğrulanır) go1.27.4 kaynaktan derlenir;
# /usr/lib/go altına kurulur. Varsayılan GOAMD64=v1 (taban x86-64).
build_stage go go1.27.4.src.tar.gz bash -ec '
    boot=$(mktemp -d /tmp/go-bootstrap.XXXXXXXX)
    tar -xf /sources/blfs/go1.26.11.linux-amd64.tar.gz -C "$boot"
    cd src
    GOROOT_BOOTSTRAP="$boot/go" GOCACHE=/tmp/go-build-cache ./make.bash
    cd ..
    rm -rf "$boot"
    mkdir -p "$NOXOS_STAGE/usr/lib/go" "$NOXOS_STAGE/usr/bin"
    for item in bin pkg src lib misc api VERSION go.env; do
        [ -e "$item" ] && cp -a "$item" "$NOXOS_STAGE/usr/lib/go/"
    done
    rm -rf "$NOXOS_STAGE/usr/lib/go/pkg/obj"
    ln -s ../lib/go/bin/go "$NOXOS_STAGE/usr/bin/go"
    ln -s ../lib/go/bin/gofmt "$NOXOS_STAGE/usr/bin/gofmt"
    "$NOXOS_STAGE/usr/lib/go/bin/go" version
'

# rpm-sequoia: rpm 4.20 için OpenPGP arka ucu (Sequoia), OpenSSL kripto arka ucuyla.
# Crate bağımlılıkları derleme sırasında crates.io adresinden indirilir.
build_stage rpm-sequoia rpm-sequoia-1.10.3.tar.gz bash -ec '
    export CARGO_HOME="$PWD/.cargo-home" PREFIX=/usr LIBDIR=/usr/lib
    cargo build --release --no-default-features --features crypto-openssl
    install -Dm0755 target/release/librpm_sequoia.so "$NOXOS_STAGE/usr/lib/librpm_sequoia.so.1"
    ln -s librpm_sequoia.so.1 "$NOXOS_STAGE/usr/lib/librpm_sequoia.so"
    install -Dm0644 target/release/rpm-sequoia.pc "$NOXOS_STAGE/usr/lib/pkgconfig/rpm-sequoia.pc"
'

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

# rpm 4.20.1: OpenPGP işlemleri rpm-sequoia (Rust, OpenSSL kripto) ile. Sequoia olmadan 4.20
# imzaları reddeden bir taslağa düşer; bu yüzden rpm-sequoia önce derlenir (grup 0).
# Özet kriptosu libgcrypt, veritabanı SQLite/NDB; Python, SELinux, audit, D-Bus ve NLS kapalı.
build_stage rpm rpm-4.20.1.tar.bz2 bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_INSTALL_SYSCONFDIR=/etc -DCMAKE_INSTALL_LOCALSTATEDIR=/var \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DENABLE_PYTHON=OFF -DENABLE_NLS=OFF -DENABLE_OPENMP=OFF -DENABLE_TESTSUITE=OFF \
        -DWITH_SELINUX=OFF -DWITH_DBUS=OFF -DWITH_AUDIT=OFF -DWITH_FAPOLICYD=OFF \
        -DWITH_SEQUOIA=ON -DWITH_OPENSSL=OFF -DWITH_LIBDW=OFF
    make -j"$(nproc)"
    # Başka bir rpm sürümünün dosyaları kalırsa iki sürüm karışır ("Duplicate Os entries");
    # kurulumdan önce eski rpm dosyaları kaldırılır.
    rm -rf /usr/lib/rpm /usr/lib/rpm-plugins /usr/include/rpm /usr/lib/cmake/rpm
    # Adlar açıkça yazılır: librpm*.so* kalıbı librpm_sequoia.so dosyasını da siler.
    rm -f /usr/lib/librpm.so* /usr/lib/librpmio.so* /usr/lib/librpmbuild.so* /usr/lib/librpmsign.so* \
        /usr/lib/pkgconfig/rpm.pc
    make DESTDIR="$NOXOS_STAGE" install
    LD_LIBRARY_PATH="$NOXOS_STAGE/usr/lib" "$NOXOS_STAGE/usr/bin/rpm" --version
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

# sdbus-c++: dnf5 otomatik güncelleme, needs_restarting ve systemd entegrasyonu için.
build_stage sdbus-cpp sdbus-cpp-2.4.0.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_BUILD_TYPE=Release -DSDBUSCPP_BUILD_DOCS=OFF -DSDBUSCPP_BUILD_TESTS=OFF \
        -DSDBUSCPP_BUILD_EXAMPLES=OFF -DSDBUSCPP_BUILD_CODEGEN=OFF
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

# dnf5: komut satırı, eklentiler (automatic, needs_restarting dahil) ve systemd entegrasyonu
# (offline işlemler, kapanma engelleme). D-Bus arka plan hizmeti, Python/Perl/Ruby bağlayıcıları,
# kılavuz, testler, modülmd ve appstream/manifest eklentileri kapalı.
build_stage dnf5 dnf5-5.4.9.0.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    cmake .. -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
        -DCMAKE_INSTALL_SYSCONFDIR=/etc -DCMAKE_INSTALL_LOCALSTATEDIR=/var \
        -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DWITH_DNF5DAEMON_CLIENT=OFF -DWITH_DNF5DAEMON_SERVER=OFF \
        -DWITH_PLUGIN_APPSTREAM=OFF -DWITH_PLUGIN_MANIFEST=OFF -DWITH_PLUGIN_RHSM_CONTAINER=OFF \
        -DWITH_PLUGIN_SYSTEMD_INHIBIT=ON -DWITH_PYTHON_PLUGINS_LOADER=OFF \
        -DWITH_MODULEMD=OFF -DWITH_SYSTEMD=ON -DWITH_HTML=OFF -DWITH_MAN=OFF \
        -DWITH_TRANSLATIONS=OFF -DWITH_TESTS=OFF -DWITH_PYTHON3=OFF -DWITH_PERL5=OFF \
        -DWITH_RUBY=OFF -DWITH_DNF5_OBSOLETES_DNF=OFF
    make -j"$(nproc)"
    make DESTDIR="$NOXOS_STAGE" install
'

# =====================================================================================
# Faz 6, grup 2: Flatpak (bubblewrap, ostree, appstream ve bağımlılıkları)
# =====================================================================================

build_stage libseccomp libseccomp-2.6.0.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# bubblewrap setuid değil: çekirdekte USER_NS açık, kullanıcı ad alanlarıyla çalışır.
build_stage bubblewrap bubblewrap-0.13.1.tar.xz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dman=disabled -Dselinux=disabled \
        -Dtests=false -Dbash_completion=disabled -Dzsh_completion=disabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage xdg-dbus-proxy xdg-dbus-proxy-0.1.9.tar.xz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dman=disabled -Dtests=false \
        -Dinstalled_tests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage json-glib json-glib-1.10.6.tar.xz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dintrospection=disabled \
        -Ddocumentation=disabled -Dgtk_doc=disabled -Dman=false -Dtests=false -Dinstalled_tests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# shared-mime-info: dosya türü veritabanı (gdk-pixbuf, Flatpak ve masaüstü kullanır).
build_stage shared-mime-info shared-mime-info-2.4.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dupdate-mimedb=true \
        -Dbuild-tools=true -Dbuild-translations=false -Dbuild-tests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# gdk-pixbuf 2.42: yalnızca gömülü PNG yükleyicisi (2.44+ yükleyicileri Rust ile yazılmış glycin ister).
build_stage gdk-pixbuf gdk-pixbuf-2.42.12.tar.xz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dpng=enabled -Djpeg=disabled \
        -Dtiff=disabled -Dgif=disabled -Dothers=disabled -Dbuiltin_loaders=png \
        -Dgtk_doc=false -Ddocs=false -Dman=false -Dintrospection=disabled -Dtests=false \
        -Dinstalled_tests=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage libxmlb libxmlb-0.3.22.tar.xz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dgtkdoc=false -Dintrospection=false \
        -Dtests=false -Dstemmer=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage libyaml yaml-0.2.5.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage appstream appstream-1.0.6.tar.xz bash -ec '
    patch -Np1 -i /sources/blfs/patches/appstream-1.0.6-noxos.patch
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dstemming=false -Dsystemd=true \
        -Dvapi=false -Dqt=false -Dcompose=false -Dapt-support=false -Dgir=false \
        -Dsvg-support=false -Dzstd-support=true -Ddocs=false -Dapidocs=false -Dinstall-docs=false
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage fuse3 fuse-3.17.4.tar.gz bash -ec '
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --buildtype=release -Dexamples=false -Dtests=false \
        -Dutils=true -Dudevrulesdir=/usr/lib/udev/rules.d -Dinitscriptdir=
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

build_stage ostree libostree-2026.7.tar.xz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static \
        --with-curl --without-soup --without-soup3 --with-gpgme --with-crypto=openssl \
        --with-openssl --without-composefs --with-libarchive --with-libsystemd \
        --without-dracut --without-mkinitcpio --disable-gtk-doc --disable-man \
        --disable-introspection --disable-installed-tests \
        --with-systemdsystemunitdir=/usr/lib/systemd/system
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# pyparsing: flatpak derlemesinde variant-schema-compiler aracı için gerekir (saf Python, flit_core).
build_stage python-pyparsing pyparsing-3.2.3.tar.gz bash -ec '
    pip3 install --no-build-isolation --no-deps --no-index --root="$NOXOS_STAGE" --prefix=/usr .
'

# flatpak: sistem bubblewrap ve xdg-dbus-proxy kullanılır; Wayland güvenlik bağlamı Faz 7'de
# Wayland gelince açılır. Sistem yardımcısı için flatpak kullanıcısı (sysusers yok) burada açılır.
build_stage flatpak flatpak-1.18.6.tar.xz bash -ec '
    getent group flatpak >/dev/null || groupadd -r flatpak
    getent passwd flatpak >/dev/null || useradd -r -g flatpak -d /var/empty -s /usr/bin/false \
        -c "Flatpak system helper" flatpak
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --sysconfdir=/etc --localstatedir=/var --buildtype=release \
        -Dsystem_bubblewrap=bwrap -Dsystem_dbus_proxy=xdg-dbus-proxy -Dsystem_helper=enabled \
        -Dsystemd=enabled -Dseccomp=enabled -Dlibzstd=enabled -Ddconf=disabled \
        -Dmalcontent=disabled -Dxauth=disabled -Dwayland_security_context=disabled \
        -Dgir=disabled -Dgtkdoc=disabled -Ddocbook_docs=disabled -Dman=disabled \
        -Dtests=false -Dinstalled_tests=false -Dselinux_module=disabled \
        -Dsystemdsystemunitdir=/usr/lib/systemd/system
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
'

# =====================================================================================
# Faz 6, grup 3: konteyner katmanı (podman, crun, conmon, pasta, fuse-overlayfs, distrobox)
# =====================================================================================

build_stage crun crun-1.31.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'

build_stage conmon conmon-2.2.1.tar.gz bash -ec '
    make PREFIX=/usr bin/conmon
    install -Dm0755 bin/conmon "$NOXOS_STAGE/usr/bin/conmon"
'

build_stage fuse-overlayfs fuse-overlayfs-1.18.tar.gz bash -ec '
    ./autogen.sh
    ./configure --prefix=/usr
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# passt/pasta: rootless konteynerler için kullanıcı alanı ağ yığını.
build_stage passt passt-2026_12_04.a39d958.tar.bz2 bash -ec '
    make VERSION=2026_12_04.a39d958
    make DESTDIR="$NOXOS_STAGE" prefix=/usr install
'

# netavark: podman 6 ağ arka ucu; podman onsuz hiçbir komutu çalıştırmaz (import dahil).
# Crate bağımlılıkları netavarkın kendi vendor arşivinden (ağsız). DHCP vekili için gereken protoc,
# resmi protoc ikilisinden yalnızca derleme sırasında kullanılır, sisteme kurulmaz.
build_stage netavark netavark-2.1.0.tar.gz bash -ec '
    # build.rs src/proto/proxy.proto dosyasını "proto" arama yolu dışından verir; yeni protoc bunu
    # reddeder. Arama yolu kaynak köküne (.) çevrilir.
    sed -i "s|&\[Path::new(\"proto\")\]|\&[Path::new(\".\")]|" build.rs
    grep -q "Path::new(\".\")" build.rs
    tar -xf /sources/blfs/netavark-v2.1.0-vendor.tar.gz
    mkdir -p .cargo
    cat > .cargo/config.toml <<TOML
[source.crates-io]
replace-with = "vendored-sources"

[source.vendored-sources]
directory = "vendor"
TOML
    pt=$(mktemp -d /tmp/protoc.XXXXXXXX)
    python3 -c "import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])" \
        /sources/blfs/protoc-36.2-linux-x86_64.zip "$pt"
    chmod 0755 "$pt/bin/protoc"
    export PROTOC="$pt/bin/protoc" PROTOC_INCLUDE="$pt/include" CARGO_HOME="$PWD/.cargo-home"
    cargo build --release --frozen
    install -Dm0755 target/release/netavark "$NOXOS_STAGE/usr/libexec/podman/netavark"
    rm -rf "$pt"
    "$NOXOS_STAGE/usr/libexec/podman/netavark" --version
'

# podman: Go ile; btrfs ve devicemapper sürücüleri kapalı, imza doğrulaması saf Go OpenPGP ile.
# Ağ arka ucu netavark; aardvark-dns (kullanıcı tanımlı ağlarda DNS) yok.
build_stage podman podman-6.2.1.tar.gz bash -ec '
    export GOCACHE=/tmp/podman-go-cache GOPATH=/tmp/podman-gopath GOFLAGS=-buildvcs=false
    make PREFIX=/usr BUILDTAGS="seccomp systemd exclude_graphdriver_btrfs exclude_graphdriver_devicemapper containers_image_openpgp" \
        binaries
    make PREFIX=/usr DESTDIR="$NOXOS_STAGE" install.bin install.systemd
    rm -rf /tmp/podman-go-cache /tmp/podman-gopath
'

build_stage distrobox distrobox-1.8.2.6.tar.gz bash -ec '
    ./install --prefix "$NOXOS_STAGE/usr"
'

touch "$state/verified"
printf 'Faz 6 paketleri kuruldu.
'
