#!/bin/bash
set -euo pipefail
export LC_ALL=C

state=/sources/.phase7
src=/sources/blfs
mkdir -p "$state/logs" "$state/files"
# Başarısız aşamaların geçici dizinleri (Faz 6 ile aynı adlar) önceki çalıştırmadan kalmış olabilir.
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
        tar -xf "/sources/blfs/$archive" -C "$work"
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

# Ortak derleme kalıpları. Alt kabuklara (bash -ec) geçmeleri için dışa aktarılır.
# Ağır C++ derlemelerinde iş sayısı belleğe göre sınırlanır (derleyici başına ~1,5 GB).
mem_jobs() {
    awk -v n="$(nproc)" '/MemTotal/ { j = int($2 / 1572864); if (j < 1) j = 1; if (j > n) j = n; print j }' /proc/meminfo
}
xorg_autotools() {
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static --disable-docs \
        --disable-specs --disable-devel-docs --without-xmlto --without-fop --without-xsltproc \
        --without-doxygen "$@"
    make
    make DESTDIR="$NOXOS_STAGE" install
}
meson_build() {
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --sysconfdir=/etc --localstatedir=/var --buildtype=release \
        --wrap-mode=nodownload "$@"
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
}
cmake_build() {
    mkdir nox-build
    cd nox-build
    cmake .. -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SKIP_INSTALL_RPATH=ON "$@"
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
}
pip_install() {
    pip3 install --no-build-isolation --no-deps --no-index --root="$NOXOS_STAGE" --prefix=/usr .
}
export -f mem_jobs xorg_autotools meson_build cmake_build pip_install


# =====================================================================================
# Faz 7, grup 1: Wayland, X kütüphaneleri, Mesa (OpenGL/Vulkan), Xwayland ve fontlar
# =====================================================================================

# Meson: LFS 1.8.3 yerine güncel sürüm (fontconfig 2.18 ve sonrası >= 1.11 ister). Yeni sürüm sahneye
# kurulduktan sonra eski sürümün kayıt dizini silinir; mesonbuild dizini kopyalamada yenisiyle değişir.
build_stage meson meson-1.12.1.tar.gz bash -ec '
    pip_install
    grep -Eq "^version = .1\.12\." "$NOXOS_STAGE"/usr/lib/python3*/site-packages/mesonbuild/coredata.py
    rm -rf /usr/lib/python3*/site-packages/meson-1.8*.dist-info /usr/lib/python3*/site-packages/mesonbuild
'

# Mesa kod üreticileri için Python modülleri.
build_stage python-markupsafe markupsafe-3.0.4.tar.gz pip_install
build_stage python-mako mako-1.4.3.tar.gz pip_install
build_stage python-pyyaml pyyaml-6.0.4.tar.gz pip_install

build_stage wayland wayland-1.26.0.tar.xz meson_build -Ddocumentation=false -Dtests=false
build_stage wayland-protocols wayland-protocols-1.50.tar.xz meson_build -Dtests=false

# X protokol başlıkları ve kütüphaneleri: Xwayland, Mesa GLX/X11 platformu, Qt xcb eklentisi ve
# X uygulamaları (Xwayland altında) için.
build_stage util-macros util-macros-1.20.2.tar.xz xorg_autotools
build_stage xorgproto xorgproto-2026.1.tar.xz meson_build -Dlegacy=false
build_stage xcb-proto xcb-proto-1.17.0.tar.xz bash -ec '
    PYTHON=python3 ./configure --prefix=/usr
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage font-util font-util-1.4.2.tar.xz xorg_autotools
build_stage libXau libXau-1.0.12.tar.xz xorg_autotools
build_stage libXdmcp libXdmcp-1.1.5.tar.xz xorg_autotools
build_stage libxcb libxcb-1.17.0.tar.xz xorg_autotools
build_stage xtrans xtrans-1.6.0.tar.xz xorg_autotools
build_stage libX11 libX11-1.8.14.tar.xz xorg_autotools
build_stage libXext libXext-1.3.7.tar.xz xorg_autotools
build_stage libXfixes libXfixes-6.0.2.tar.xz xorg_autotools
build_stage libXrender libXrender-0.9.13.tar.xz xorg_autotools
build_stage libXrandr libXrandr-1.5.5.tar.xz xorg_autotools
build_stage libXi libXi-1.8.4.tar.xz xorg_autotools
build_stage libXdamage libXdamage-1.1.7.tar.xz xorg_autotools
build_stage libXxf86vm libXxf86vm-1.1.7.tar.xz xorg_autotools
build_stage libxshmfence libxshmfence-1.3.3.tar.xz xorg_autotools
build_stage libXcursor libXcursor-1.2.3.tar.xz xorg_autotools
build_stage libXinerama libXinerama-1.1.6.tar.xz xorg_autotools
build_stage libXtst libXtst-1.2.6.tar.xz xorg_autotools
build_stage libXcomposite libXcomposite-0.4.7.tar.xz xorg_autotools
build_stage libICE libICE-1.1.2.tar.xz xorg_autotools
build_stage libSM libSM-1.2.6.tar.xz xorg_autotools
build_stage libxkbfile libxkbfile-1.2.0.tar.xz meson_build
build_stage libfontenc libfontenc-1.1.10.tar.xz xorg_autotools
build_stage libXfont2 libXfont2-2.0.10.tar.xz xorg_autotools
build_stage libxcvt libxcvt-0.1.3.tar.xz meson_build
build_stage xcb-util xcb-util-0.4.1.tar.xz xorg_autotools
build_stage xcb-util-wm xcb-util-wm-0.4.2.tar.xz xorg_autotools
build_stage xcb-util-image xcb-util-image-0.4.1.tar.xz xorg_autotools
build_stage xcb-util-keysyms xcb-util-keysyms-0.4.1.tar.xz xorg_autotools
build_stage xcb-util-renderutil xcb-util-renderutil-0.3.10.tar.xz xorg_autotools
build_stage xcb-util-cursor xcb-util-cursor-0.1.6.tar.xz xorg_autotools
build_stage xcb-util-errors xcb-util-errors-1.0.1.tar.xz xorg_autotools
build_stage xkbcomp xkbcomp-1.5.0.tar.xz xorg_autotools
# pixman SSE2/SSSE3 yollarını çalışma zamanında işlemci denetimiyle seçer.
build_stage pixman pixman-0.46.4.tar.xz meson_build -Dtests=disabled -Ddemos=disabled -Dgtk=disabled \
    -Dlibpng=disabled

# Giriş aygıtları ve oturum (seat) yönetimi: compositor yetkisiz kullanıcıyla logind üzerinden açılır.
build_stage mtdev mtdev-1.1.7.tar.bz2 bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage libinput libinput-1.32.0.tar.gz meson_build -Dudev-dir=/usr/lib/udev -Dlibwacom=false \
    -Ddebug-gui=false -Dtests=false -Ddocumentation=false
build_stage seatd seatd-0.9.3.tar.gz meson_build -Dlibseat-logind=systemd -Dlibseat-seatd=enabled \
    -Dlibseat-builtin=disabled -Dserver=enabled -Dexamples=disabled -Dman-pages=disabled
build_stage hwdata hwdata-0.414.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-blacklist
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage libdisplay-info libdisplay-info-0.4.0.tar.xz meson_build

# Yazı tipi yığını. harfbuzz ICU olmadan; Qt6 ve Kitty sistem harfbuzz kullanır.
build_stage fontconfig fontconfig-2.18.4.tar.xz meson_build -Ddoc=disabled -Dtests=disabled \
    -Dnls=disabled -Dcache-build=disabled
build_stage harfbuzz harfbuzz-15.2.0.tar.xz meson_build -Dfreetype=enabled -Dglib=enabled \
    -Dgobject=enabled -Dintrospection=enabled -Dcairo=disabled -Dicu=disabled -Dtests=disabled \
    -Ddocs=disabled -Dutilities=disabled -Dbenchmark=disabled

# OpenGL dağıtıcısı: Mesa ve NVIDIA sürücüsü aynı sistemde birlikte kurulabilir (nvidia profili).
build_stage libglvnd libglvnd-1.7.0.tar.gz meson_build
build_stage libepoxy libepoxy-1.5.10.tar.xz meson_build -Ddocs=false -Dtests=false

# Vulkan ve SPIR-V: hepsi aynı Vulkan SDK etiketinden (vulkan-sdk-1.4.363.0).
build_stage vulkan-headers vulkan-headers-1.4.363.0.tar.gz cmake_build
build_stage vulkan-loader vulkan-loader-1.4.363.0.tar.gz cmake_build -DBUILD_TESTS=OFF
build_stage spirv-headers spirv-headers-1.4.363.0.tar.gz cmake_build
build_stage spirv-tools spirv-tools-1.4.363.0.tar.gz cmake_build -DSPIRV_WERROR=OFF \
    -DBUILD_SHARED_LIBS=ON -DSPIRV_TOOLS_BUILD_STATIC=OFF -DSPIRV-Headers_SOURCE_DIR=/usr \
    -DSPIRV_SKIP_TESTS=ON
build_stage glslang glslang-1.4.363.0.tar.gz cmake_build -DALLOW_EXTERNAL_SPIRV_TOOLS=ON \
    -DBUILD_SHARED_LIBS=ON -DGLSLANG_TESTS=OFF -DENABLE_OPT=ON
# Translator, spirv-headers-tag.conf dosyasında sabitlenen SPIRV-Headers commit sürümünü ister (SDK
# etiketinden yeni Intel komutları). Sistem başlıkları değişmez: o sürüm yalnızca bu derlemede kullanılır.
build_stage spirv-llvm-translator spirv-llvm-translator-23.1.4.tar.gz bash -ec '
    grep -qx 5c6004e758e0c80185ef2cee93ae5c10fa342a5b spirv-headers-tag.conf
    mkdir nox-headers
    tar -xf /sources/blfs/spirv-headers-5c6004e7.tar.gz -C nox-headers --strip-components=1
    cmake_build -DBUILD_SHARED_LIBS=ON -DLLVM_DIR=/usr/lib/cmake/llvm \
        -DLLVM_EXTERNAL_SPIRV_HEADERS_SOURCE_DIR="$PWD/nox-headers" -DLLVM_SPIRV_INCLUDE_TESTS=OFF
'


# Video hızlandırma API (VA-API); Mesa radeonsi/nouveau VA sürücüsünü buna karşı derler.
build_stage libva libva-2.24.1.tar.bz2 meson_build -Dwith_x11=yes -Dwith_wayland=yes -Dwith_glx=no \
    -Denable_docs=false

# NVK (NVIDIA Vulkan) Rust ile yazılmıştır: bindgen ve cbindgen gerekir. Bağımlı crate kaynakları
# derleme sırasında crates.io üzerinden indirilir (Cargo.lock ile sabit).
build_stage bindgen-cli bindgen-cli-0.73.2.crate bash -ec '
    export CARGO_HOME="$PWD/.cargo-home"
    cargo build --release --locked
    install -Dm0755 target/release/bindgen "$NOXOS_STAGE/usr/bin/bindgen"
    "$NOXOS_STAGE/usr/bin/bindgen" --version
'
build_stage cbindgen cbindgen-0.29.4.crate bash -ec '
    export CARGO_HOME="$PWD/.cargo-home"
    cargo build --release --locked
    install -Dm0755 target/release/cbindgen "$NOXOS_STAGE/usr/bin/cbindgen"
    "$NOXOS_STAGE/usr/bin/cbindgen" --version
'

# libdrm: Mesa 26.3 >= 2.4.133 ister; Faz 5 2.4.125 kurmuştu (aynı seçenekler). Yeni sürümde bulunmayan
# eski kütüphane dosyaları silinir (artık sahipsiz dosya kalmasın). RPM kaydında paket adı libdrm.
build_stage libdrm-update libdrm-2.4.134.tar.xz bash -ec '
    meson_build -Dudev=true -Dvalgrind=disabled -Dtests=false -Dman-pages=disabled \
        -Dintel=disabled -Dcairo-tests=disabled
    for f in /usr/lib/libdrm*.so.*; do
        [ -e "$NOXOS_STAGE$f" ] || [ -L "$NOXOS_STAGE$f" ] || rm -fv "$f"
    done
    grep -q "^Version: 2.4.134" "$NOXOS_STAGE/usr/lib/pkgconfig/libdrm.pc"
'

# GPU donanım yazılımı: Faz 5 amdgpu ve i915 kurar; burada eski AMD (radeon), yeni Intel (xe) ve NVIDIA
# (nouveau/NVK için GSP; Turing ve sonrası bu olmadan çalışmaz) eklenir. Aynı linux-firmware arşivi.
build_stage linux-firmware-gpu linux-firmware-20261124.tar.xz bash -ec '
    fw="$NOXOS_STAGE/usr/lib/firmware"
    mkdir -p "$fw"
    for item in radeon xe nvidia; do
        [ -d "$item" ]
        cp -a --parents "$item" "$fw"/
    done
    find "$fw" -xtype l -print -delete
'

# Mesa: AMD (radeonsi, r600, radv), Intel (iris, crocus, anv, hasvk), NVIDIA (nouveau, nvk), sanal
# makineler (virgl, svga, venus), zink ve yazılım çizimi (llvmpipe, lavapipe). Patentli video
# kodekleri kapalı (all_free). NVK crate kaynakları imzalı Mesa arşivindeki wrap dosyalarında
# sha256 ile sabitlenmiştir ve meson tarafından indirilir.
build_stage mesa mesa-26.3.1.tar.xz bash -ec '
    jobs=$(mem_jobs)
    echo "Mesa paralel iş: $jobs"
    mkdir nox-build
    cd nox-build
    meson setup .. --prefix=/usr --sysconfdir=/etc --localstatedir=/var --buildtype=release \
        -Dplatforms=x11,wayland \
        -Dgallium-drivers=radeonsi,r600,iris,crocus,nouveau,zink,llvmpipe,softpipe,virgl,svga \
        -Dvulkan-drivers=amd,intel,intel_hasvk,nouveau,swrast,virtio \
        -Dvulkan-layers=device-select,overlay \
        -Dglvnd=enabled -Dgbm=enabled -Degl=enabled -Dgles1=disabled -Dgles2=enabled \
        -Dllvm=enabled -Dshared-llvm=enabled -Dgallium-va=enabled -Dvideo-codecs=all_free \
        -Dvalgrind=disabled -Dlibunwind=disabled -Dlmsensors=disabled -Dbuild-tests=false \
        -Dmicrosoft-clc=disabled
    ninja -j"$jobs"
    DESTDIR="$NOXOS_STAGE" ninja install
    ls "$NOXOS_STAGE"/usr/lib/dri/radeonsi_dri.so "$NOXOS_STAGE"/usr/lib/libvulkan_nouveau.so \
        "$NOXOS_STAGE"/usr/lib/libEGL_mesa.so.0 "$NOXOS_STAGE"/usr/lib/libgbm.so.1
'

# Xwayland: Wayland oturumunda X uygulamaları (glamor ile GPU hızlandırmalı). Ağ dinleme kapalı.
build_stage xwayland xwayland-24.1.15.tar.xz meson_build -Dglamor=true -Dxvfb=false -Dxdmcp=false \
    -Dxdm-auth-1=false -Dsecure-rpc=false -Dlibdecor=false -Dlisten_tcp=false \
    -Dxkb_output_dir=/var/lib/xkb -Ddocs=false -Ddevel-docs=false

# Yazı tipleri: masaüstü yapılandırmalarının kullandığı aileler (Caelestia, Kitty, Hyprland).
build_stage inter-fonts - bash -ec '
    python3 -c "import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(\"x\")" "/sources/blfs/Inter-4.1.zip"
    install -d "$NOXOS_STAGE/usr/share/fonts/inter"
    install -m0644 x/extras/ttf/Inter-*.ttf "$NOXOS_STAGE/usr/share/fonts/inter/"
'
build_stage noto-sans-fonts - bash -ec '
    python3 -c "import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(\"x\")" "/sources/blfs/NotoSans-v2.015.zip"
    install -d "$NOXOS_STAGE/usr/share/fonts/noto"
    install -m0644 x/NotoSans/unhinted/ttf/NotoSans-*.ttf "$NOXOS_STAGE/usr/share/fonts/noto/"
'
build_stage jetbrains-mono-nerd-font - bash -ec '
    mkdir x
    tar -xf "/sources/blfs/JetBrainsMono-nerd-3.5.1.tar.xz" -C x
    install -d "$NOXOS_STAGE/usr/share/fonts/jetbrains-mono-nerd"
    install -m0644 x/JetBrainsMonoNerdFont-*.ttf "$NOXOS_STAGE/usr/share/fonts/jetbrains-mono-nerd/"
'
build_stage space-grotesk-fonts - bash -ec '
    python3 -c "import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(\"x\")" "/sources/blfs/SpaceGrotesk-2.0.0.zip"
    install -d "$NOXOS_STAGE/usr/share/fonts/space-grotesk"
    install -m0644 x/SpaceGrotesk-2.0.0/ttf/static/SpaceGrotesk-*.ttf "$NOXOS_STAGE/usr/share/fonts/space-grotesk/"
'
build_stage material-symbols-rounded-fonts - bash -ec '
    install -Dm0644 "/sources/blfs/material-symbols-rounded-10ecc147.ttf" \
        "$NOXOS_STAGE/usr/share/fonts/material-symbols/MaterialSymbolsRounded.ttf"
'

touch "$state/group1.done"
printf 'Faz 7 grup 1 (Wayland, X, Mesa, Xwayland, fontlar) kuruldu.\n'
