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
    ninja -j"$(mem_jobs)"
    DESTDIR="$NOXOS_STAGE" ninja install
}
cmake_build() {
    mkdir nox-build
    cd nox-build
    cmake .. -G Ninja -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_SKIP_INSTALL_RPATH=ON "$@"
    ninja -j"$(mem_jobs)"
    DESTDIR="$NOXOS_STAGE" ninja install
}
pip_install() {
    pip3 install --no-build-isolation --no-deps --no-index --root="$NOXOS_STAGE" --prefix=/usr .
}
xfce_autotools() {
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static --disable-gtk-doc         --disable-introspection --disable-vala "$@"
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
}
kf6_build() {
    cmake_build -DBUILD_TESTING=OFF -DBUILD_QCH=OFF -DBUILD_PYTHON_BINDINGS=OFF -DKDE_INSTALL_USE_QT_SYS_PATHS=ON "$@"
}
export -f mem_jobs xorg_autotools meson_build cmake_build pip_install xfce_autotools kf6_build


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
    # WHENCE "Link:" girdileri (ör. nvidia/ad107 -> ad102, ad102/gsp/gsp-570.144.bin -> ga102) arşivde yoktur;
    # copy-firmware.sh bunları üretir. Ham dizin kopyası RTX 40 (Ada) için GSP imajını eksik bırakır ve
    # nouveau ekranı hiç açamaz (gerçek donanım testi, Lenovo 82XV).
    tmp=$(mktemp -d)
    ./copy-firmware.sh "$tmp" >/dev/null
    for item in radeon xe nvidia; do
        [ -d "$tmp/$item" ]
        (cd "$tmp" && cp -a --parents "$item" "$fw"/)
    done
    rm -rf "$tmp"
    find "$fw" -xtype l -print -delete
    test -e "$fw/nvidia/ad107/gsp/gsp-570.144.bin"
'

# Intel SOF (Sound Open Firmware): Alder Lake ve sonrası dizüstülerde ses yolu ve dijital mikrofon. linux-firmware içinde
# değildir (ayrı proje). Hata ayıklama sözlükleri (.ldc) alınmaz.
build_stage sof-firmware sof-bin-2026.09.2.tar.gz bash -ec '
    fw="$NOXOS_STAGE/usr/lib/firmware/intel"
    mkdir -p "$fw" "$NOXOS_STAGE/usr/share/licenses/sof-firmware"
    for d in sof sof-ipc4 sof-ipc4-lib sof-tplg sof-ipc4-tplg sof-ace-tplg; do
        [ -d "$d" ] || continue
        cp -a "$d" "$fw"/
    done
    find "$fw" -name "*.ldc" -delete
    cp -a LICENCE.Intel "$NOXOS_STAGE/usr/share/licenses/sof-firmware/"
    test -e "$fw/sof/sof-adl.ri"
    test -d "$fw/sof-tplg"
'

# Bibata Modern Classic imleç teması (hazır XCursor; MIT). Varsayılan imleç: /usr/share/icons/default/index.theme.
build_stage bibata-cursor Bibata-Modern-Classic.tar.xz bash -ec '
    d="$NOXOS_STAGE/usr/share/icons"
    install -d "$d" "$d/default"
    cp -a ../Bibata-Modern-Classic "$d/" 2>/dev/null || cp -a . "$d/Bibata-Modern-Classic"
    printf "[Icon Theme]\nInherits=Bibata-Modern-Classic\n" > "$d/default/index.theme"
    test -e "$d/Bibata-Modern-Classic/cursors/left_ptr"
'

# alsa-ucm-conf: ALSA UCM profilleri. SOF/HDA dizüstülerde kulaklık-hoparlör geçişi ve mikrofon yolu bunlara bağlıdır;
# yoksa WirePlumber yalnızca ham ALSA kontrolleriyle çalışır ve kulaklık çıkışı seçilemez.
build_stage alsa-ucm-conf alsa-ucm-conf-1.2.16.1.tar.bz2 bash -ec '
    mkdir -p "$NOXOS_STAGE/usr/share/alsa" "$NOXOS_STAGE/usr/share/licenses/alsa-ucm-conf"
    cp -a ucm2 "$NOXOS_STAGE/usr/share/alsa/"
    cp -a LICENSE "$NOXOS_STAGE/usr/share/licenses/alsa-ucm-conf/"
    test -d "$NOXOS_STAGE/usr/share/alsa/ucm2/conf.d"
'

# sbc: Bluetooth A2DP için temel ses kodeği; PipeWire'in BlueZ5 arka ucu bunu ister.
build_stage sbc sbc-2.2.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static --disable-tools --disable-tester
    make
    make DESTDIR="$NOXOS_STAGE" install
'

# PipeWire yeniden derleme: ilk kurulum BlueZ5 kapalıydı (Faz 5), bu yüzden Bluetooth kulaklık/hoparlör ses aygıtı yoktu.
# Aynı seçenekler, yalnızca -Dbluez5=enabled (libdbus ve sbc artık var).
# PipeWire BlueZ5 arka ucu <bluetooth/bluetooth.h> ister; Faz 5 bluez'i --enable-library olmadan kurmuştu. Aynı sürüm,
# yalnızca kütüphane (libbluetooth, başlıklar, bluez.pc) açık olarak yeniden kurulur.
build_stage bluez-library bluez-5.83.tar.xz bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var \
        --enable-library --disable-manpages --disable-obex --disable-mesh --disable-midi --disable-static \
        --with-systemdsystemunitdir=/usr/lib/systemd/system \
        --with-systemduserunitdir=/usr/lib/systemd/user
    make
    make DESTDIR="$NOXOS_STAGE" install
    test -e "$NOXOS_STAGE/usr/include/bluetooth/bluetooth.h"
'

build_stage pipewire-bluez5 pipewire-1.4.9.tar.gz bash -ec '
    mkdir build
    cd build
    meson setup .. --prefix=/usr --buildtype=release \
        -Dexamples=disabled -Dtests=disabled -Ddocs=disabled -Dman=disabled \
        -Dsession-managers=[] -Dsystemd=enabled -Dsystemd-user-service=enabled \
        -Dsystemd-system-service=disabled -Dbluez5=enabled -Dgstreamer=disabled \
        -Dpipewire-alsa=enabled -Dpipewire-jack=disabled -Dpipewire-v4l2=disabled \
        -Dlibcamera=disabled -Dv4l2=disabled -Dvulkan=disabled -Dffmpeg=disabled \
        -Dlibpulse=disabled -Dsdl2=disabled -Dx11=disabled -Dx11-xfixes=disabled \
        -Dlibusb=disabled -Droc=disabled -Davahi=disabled -Decho-cancel-webrtc=disabled \
        -Dlv2=disabled -Dreadline=disabled -Dopus=disabled -Dlibmysofa=disabled \
        -Dflatpak=disabled -Dpw-cat=enabled -Dsndfile=enabled -Dudev=enabled
    ninja
    DESTDIR="$NOXOS_STAGE" ninja install
    test -e "$NOXOS_STAGE/usr/lib/spa-0.2/bluez5/libspa-bluez5.so"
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


# =====================================================================================
# Faz 7, grup 2: Qt6 (Quickshell, Caelestia ve ileride KDE için ortak motor)
# =====================================================================================

# Qt6 ve masaüstü bileşenlerinin ihtiyaç duyduğu kütüphaneler.
build_stage nasm nasm-3.02.tar.xz bash -ec '
    ./configure --prefix=/usr
    make
    make DESTDIR="$NOXOS_STAGE" install
'
# Hyprland xkbcommon >= 1.11 ister, Qt xcb eklentisi xkbcommon-x11 ister; Faz 5 sürümü ikisini de sağlamıyor.
# RPM kaydında paket adı libxkbcommon.
build_stage libxkbcommon-update libxkbcommon-1.13.3.tar.gz meson_build -Denable-docs=false \
    -Denable-wayland=false -Denable-x11=true -Denable-xkbregistry=true -Denable-tools=true
build_stage libjpeg-turbo libjpeg-turbo-3.2.1.tar.gz cmake_build -DENABLE_STATIC=FALSE \
    -DCMAKE_INSTALL_DEFAULT_LIBDIR=lib -DWITH_JAVA=FALSE -DREQUIRE_SIMD=ON
build_stage libwebp libwebp-1.6.0.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static --enable-libwebpmux --enable-libwebpdemux \
        --enable-libwebpdecoder --enable-libwebpextras --disable-gl --disable-sdl --disable-gif
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage libtiff tiff-4.7.2.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static --disable-docs --without-x
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage lcms2 lcms2-2.20.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage icu icu4c-79.1-sources.tgz bash -ec '
    cd source
    ./configure --prefix=/usr --disable-static --disable-samples --disable-tests
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage cli11 CLI11-2.7.2.tar.gz cmake_build -DCLI11_BUILD_TESTS=OFF -DCLI11_BUILD_EXAMPLES=OFF \
    -DCLI11_BUILD_DOCS=OFF

# Qt6 çekirdeği. Dizin düzeni BLFS ile aynı (ikililer /usr/lib/qt6/bin). KDE'nin de isteyeceği özellikler
# açık: D-Bus, ICU, SQLite, OpenSSL, Vulkan, XCB ve Wayland; CUPS, GTK, MySQL, PostgreSQL kapalı.
# qtbase dışındaki modüller aynı tarifle derlenir (qt_module).
build_stage qt6-base qtbase-everywhere-src-6.12.1.tar.xz bash -ec '
    jobs=$(mem_jobs)
    echo "Qt6 paralel iş: $jobs"
    mkdir nox-build
    cd nox-build
    cmake .. -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_SKIP_INSTALL_RPATH=ON \
        -DINSTALL_BINDIR=lib/qt6/bin -DINSTALL_DOCDIR=share/doc/qt6 -DINSTALL_ARCHDATADIR=lib/qt6 \
        -DINSTALL_DATADIR=share/qt6 -DINSTALL_INCLUDEDIR=include/qt6 -DINSTALL_MKSPECSDIR=lib/qt6/mkspecs \
        -DINSTALL_EXAMPLESDIR=share/doc/qt6/examples -DINSTALL_DESCRIPTIONSDIR=lib/qt6/modules \
        -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DBUILD_WITH_PCH=OFF \
        -DFEATURE_dbus=ON -DFEATURE_icu=ON -DFEATURE_glib=ON -DFEATURE_openssl_linked=ON \
        -DFEATURE_sql_sqlite=ON -DFEATURE_system_sqlite=ON -DFEATURE_sql_mysql=OFF -DFEATURE_sql_psql=OFF \
        -DFEATURE_sql_odbc=OFF -DFEATURE_cups=OFF -DFEATURE_gtk3=OFF \
        -DFEATURE_system_harfbuzz=ON -DFEATURE_system_freetype=ON -DFEATURE_system_pcre2=ON \
        -DFEATURE_system_png=ON -DFEATURE_system_jpeg=ON -DFEATURE_system_zlib=ON -DFEATURE_system_sqlite=ON \
        -DFEATURE_xcb=ON -DFEATURE_xkbcommon=ON -DFEATURE_libinput=ON -DFEATURE_mtdev=ON -DFEATURE_vulkan=ON \
        -DFEATURE_eglfs=ON -DFEATURE_kms=ON -DFEATURE_fontconfig=ON \
        -DFEATURE_journald=ON -DFEATURE_accessibility=ON
    ninja -j"$jobs"
    DESTDIR="$NOXOS_STAGE" ninja install
    LD_LIBRARY_PATH="$NOXOS_STAGE/usr/lib" "$NOXOS_STAGE/usr/lib/qt6/bin/qmake6" -v
'
qt_module() {
    mkdir nox-build
    cd nox-build
    cmake .. -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_SKIP_INSTALL_RPATH=ON \
        -DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DBUILD_WITH_PCH=OFF "$@"
    ninja -j"$(mem_jobs)"
    DESTDIR="$NOXOS_STAGE" ninja install
}
export -f qt_module
build_stage qt6-shadertools qtshadertools-everywhere-src-6.12.1.tar.xz qt_module
build_stage qt6-declarative qtdeclarative-everywhere-src-6.12.1.tar.xz qt_module
build_stage qt6-svg qtsvg-everywhere-src-6.12.1.tar.xz qt_module
build_stage qt6-wayland qtwayland-everywhere-src-6.12.1.tar.xz qt_module
build_stage qt6-imageformats qtimageformats-everywhere-src-6.12.1.tar.xz qt_module

touch "$state/group2.done"
printf 'Faz 7 grup 2 (Qt6) kuruldu.\n'


# =====================================================================================
# Faz 7, grup 3: Hyprland, Quickshell ve Caelestia kabuğu
# =====================================================================================

# --- 3a: Hyprland kütüphaneleri ve Hyprland ---------------------------------------

build_stage fribidi fribidi-1.0.18.tar.xz meson_build -Ddocs=false -Dtests=false -Dbin=false
build_stage cairo cairo-1.18.6.tar.xz meson_build -Dtests=disabled -Dxcb=enabled -Dxlib=enabled \
    -Dfontconfig=enabled -Dfreetype=enabled -Dpng=enabled -Dzlib=enabled -Dglib=enabled \
    -Dspectre=disabled -Dsymbol-lookup=disabled -Dgtk2-utils=disabled -Dlzo=disabled -Dgtk_doc=false
# pangocairo FreeType işlevlerini doğrudan çağırır ama meson betiği -lfreetype eklemez (--no-undefined).
build_stage pango pango-1.56.4.tar.xz bash -ec '
    export LDFLAGS=-lfreetype
    meson_build -Dc_args="-I/usr/include/freetype2 -include fontconfig/fontconfig.h -include fontconfig/fcfreetype.h" -Dintrospection=disabled -Ddocumentation=false -Dbuild-testsuite=false \
        -Dbuild-examples=false -Dlibthai=disabled -Dsysprof=disabled -Dxft=disabled
'
build_stage libzip libzip-1.12.1.tar.xz cmake_build -DENABLE_COMMONCRYPTO=OFF -DENABLE_GNUTLS=OFF \
    -DENABLE_MBEDTLS=OFF -DENABLE_OPENSSL=ON -DENABLE_BZIP2=ON -DENABLE_LZMA=ON -DENABLE_ZSTD=ON \
    -DBUILD_TOOLS=ON -DBUILD_REGRESS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOC=OFF
build_stage tomlplusplus tomlplusplus-3.5.1.tar.gz meson_build -Dbuild_tests=false -Dbuild_examples=false
build_stage giflib giflib-5.2.2.tar.gz bash -ec '
    make PREFIX=/usr libgif.so
    d="$NOXOS_STAGE/usr"
    install -Dm0755 libgif.so "$d/lib/libgif.so.7.2.0"
    ln -sf libgif.so.7.2.0 "$d/lib/libgif.so.7"
    ln -sf libgif.so.7.2.0 "$d/lib/libgif.so"
    install -Dm0644 gif_lib.h "$d/include/gif_lib.h"
'
# cargo-c: librsvg 2.63 C kütüphanesini cargo-cbuild ile üretir. Bağımlı crate kaynakları Cargo.lock ile
# crates.io üzerinden indirilir.
build_stage cargo-c cargo-c-0.10.28+cargo-0.101.0.crate bash -ec '
    export CARGO_HOME="$PWD/.cargo-home"
    cargo build --release --locked
    for b in cargo-capi cargo-cbuild cargo-cinstall cargo-ctest; do
        install -Dm0755 "target/release/$b" "$NOXOS_STAGE/usr/bin/$b"
    done
    "$NOXOS_STAGE/usr/bin/cargo-cbuild" --version
'
# librsvg: Rust ile yazılmıştır; bağımlı crate kaynakları Cargo.lock ile crates.io üzerinden indirilir.
build_stage librsvg librsvg-2.63.4.tar.xz bash -ec '
    export CARGO_HOME="$PWD/.cargo-home"
    meson_build -Dintrospection=disabled -Dvala=disabled -Ddocs=disabled -Dtests=false \
        -Dpixbuf=enabled -Dpixbuf-loader=enabled -Davif=disabled
'
gdk-pixbuf-query-loaders --update-cache || true

# Lua 5.5: Hyprland yapılandırması Lua ister; sistemdeki 5.4 ve LuaJIT'le çakışmaması için başlıklar
# /usr/include/lua5.5, kütüphane liblua5.5.so, ikili lua5.5, pkg-config adı lua5.5 olarak kurulur.
build_stage lua55 lua-5.5.1.tar.gz bash -ec '
    make linux MYCFLAGS=-fPIC
    cd src
    gcc -shared -o liblua5.5.so.5.5.1 -Wl,-soname,liblua5.5.so.5.5 $(ls *.o | grep -v -E "^(lua|luac)\.o$") -lm -ldl
    cd ..
    d="$NOXOS_STAGE/usr"
    install -d "$d/bin" "$d/lib/pkgconfig" "$d/include/lua5.5" "$d/share/man/man1"
    install -m0755 src/lua "$d/bin/lua5.5"
    install -m0755 src/luac "$d/bin/luac5.5"
    install -m0755 src/liblua5.5.so.5.5.1 "$d/lib/"
    ln -sf liblua5.5.so.5.5.1 "$d/lib/liblua5.5.so.5.5"
    ln -sf liblua5.5.so.5.5.1 "$d/lib/liblua5.5.so"
    install -m0644 src/lua.h src/luaconf.h src/lualib.h src/lauxlib.h src/lua.hpp "$d/include/lua5.5/"
    cat > "$d/lib/pkgconfig/lua5.5.pc" <<PC
prefix=/usr
libdir=\${prefix}/lib
includedir=\${prefix}/include/lua5.5

Name: Lua
Description: Lua 5.5
Version: 5.5.1
Libs: -L\${libdir} -llua5.5
Libs.private: -lm -ldl
Cflags: -I\${includedir}
PC
    "$d/bin/lua5.5" -v
'
build_stage abseil-cpp abseil-cpp-20260817.0.tar.gz cmake_build -DABSL_PROPAGATE_CXX_STD=ON \
    -DABSL_BUILD_TESTING=OFF -DBUILD_SHARED_LIBS=ON -DCMAKE_CXX_STANDARD=20
build_stage re2 re2-2026-12-08.tar.gz cmake_build -DBUILD_SHARED_LIBS=ON -DRE2_BUILD_TESTING=OFF \
    -DCMAKE_CXX_STANDARD=20
build_stage muparser muparser-2.3.5.tar.gz cmake_build -DENABLE_SAMPLES=OFF -DENABLE_OPENMP=OFF \
    -DBUILD_SHARED_LIBS=ON
build_stage libei libei-1.6.0.tar.gz meson_build -Dtests=disabled -Dliboeffis=disabled
build_stage libogg libogg-1.3.6.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage libvorbis libvorbis-1.3.7.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make
    make DESTDIR="$NOXOS_STAGE" install
'
# libcanberra yalnızca Hyprland bağımlılığı için: ses arka uçları ve arayüz kitaplıkları kapalı.
build_stage libcanberra libcanberra-0.30.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static --disable-oss --disable-alsa --disable-pulse \
        --disable-gstreamer --disable-gtk --disable-gtk3 --disable-tdb --disable-lynx --disable-udev
    make
    make DESTDIR="$NOXOS_STAGE" docdir=/usr/share/doc/libcanberra install
'
build_stage pugixml pugixml-1.15.tar.gz cmake_build -DBUILD_SHARED_LIBS=ON
build_stage hyprwayland-scanner hyprwayland-scanner-0.4.6.tar.gz cmake_build
build_stage hyprutils hyprutils-0.14.5.tar.gz cmake_build
build_stage hyprlang hyprlang-0.6.8.tar.gz cmake_build
build_stage hyprland-protocols hyprland-protocols-0.8.0.tar.gz cmake_build
build_stage hyprgraphics hyprgraphics-0.8.0.tar.gz cmake_build
build_stage hyprcursor hyprcursor-0.1.14.tar.gz cmake_build
build_stage aquamarine aquamarine-0.16.0.tar.gz cmake_build
build_stage hyprwire hyprwire-0.3.1.tar.gz cmake_build
# Hyprland: glaze (yalnızca başlık) FetchContent yerine yerel arşivden; hyprpm (git gerekir) kapalı.
build_stage hyprland hyprland-0.57.2.tar.gz bash -ec '
    # GCC 15.2 libstdc++ std::ranges::starts_with (C++23) sunmaz; ilk n öğeyi alıp karşılaştırmak eşdeğeridir.
    sed -i "s#std::ranges::starts_with(str_view, prefixes)#std::ranges::equal(str_view | std::views::take(prefixes.size()), prefixes)#" src/helpers/MiscFunctions.cpp
    grep -q "std::ranges::equal(str_view" src/helpers/MiscFunctions.cpp
    # std::string::subview (C++26) bu libstdc++ sürümünde yok; string_view::substr eşdeğeridir.
    sed -i "s#request.subview(i, 2)#std::string_view{request}.substr(i, 2)#" src/ipc/s1/S1.cpp
    ! grep -rq "request.subview" src
    ! grep -rq "std::ranges::starts_with" src
    mkdir nox-glaze
    tar -xf /sources/blfs/glaze-7.2.0.tar.gz -C nox-glaze --strip-components=1
    cmake_build -DNO_HYPRPM=ON -DBUILD_TESTING=OFF -DFETCHCONTENT_SOURCE_DIR_GLAZE="$PWD/nox-glaze" \
        -DFETCHCONTENT_FULLY_DISCONNECTED=ON
    "$NOXOS_STAGE/usr/bin/Hyprland" --version | head -2
'

# --- 3b: Quickshell ve Caelestia -------------------------------------------------

build_stage fftw fftw-3.3.10.tar.gz bash -ec '
    ./configure --prefix=/usr --enable-shared --disable-static --enable-threads --enable-sse2
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage iniparser iniparser-4.3.2.tar.gz cmake_build -DBUILD_SHARED_LIBS=ON -DBUILD_EXAMPLES=OFF -DBUILD_DOCS=OFF
build_stage libcava libcava-1.0.0.tar.gz meson_build
build_stage lm-sensors lm-sensors-3.6.2.tar.gz bash -ec '
    make PREFIX=/usr BUILD_STATIC_LIB=0 MANDIR=/usr/share/man ETCDIR=/etc
    make PREFIX=/usr BUILD_STATIC_LIB=0 MANDIR=/usr/share/man ETCDIR=/etc DESTDIR="$NOXOS_STAGE" install
'
build_stage ddcutil ddcutil-3.0.2.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static --enable-usb=no --enable-x11=no
    make
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage libqalculate libqalculate-5.13.2.tar.gz bash -ec '
    ./configure --prefix=/usr --disable-static
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
'
# aubio: waf 2019 sürümü Python 3.12+ ile çalışmaz (imp modülü kalktı); güncel waf ile değiştirilir.
build_stage aubio aubio-0.4.9.tar.bz2 bash -ec '
    rm -rf waflib .waf-* .waf3-*
    # Derleme betikleri python komutunu çağırır; yalnızca bu aşama için geçici bağlantı.
    mkdir nox-bin
    ln -s /usr/bin/python3 nox-bin/python
    export PATH="$PWD/nox-bin:$PATH"
    install -m0755 /sources/blfs/waf-2.1.5 ./waf
    python3 ./waf configure --prefix=/usr --libdir=/usr/lib --enable-fftw3 --enable-double --disable-tests \
        --disable-examples --disable-docs
    python3 ./waf build
    python3 ./waf install --destdir="$NOXOS_STAGE"
'
build_stage quickshell quickshell-9b0f339b.tar.gz cmake_build -DCRASH_HANDLER=OFF -DUSE_JEMALLOC=OFF \
    -DDISTRIBUTOR=NoxOS -DBUILD_TESTING=OFF -DNO_PCH=ON
# m3shapes kurulum yolunu önek altında göreli (usr/lib/qt6/qml) verdiği için önek / olur.
# Eklenti kendi kütüphanesini aynı dizinde arar: RPATH $ORIGIN gerekir (cmake_build varsayılanı RPATH atlar).
build_stage m3shapes m3shapes-32ad9ce3.tar.gz cmake_build -DCMAKE_INSTALL_PREFIX=/ \
    -DCMAKE_SKIP_INSTALL_RPATH=OFF -DCMAKE_INSTALL_RPATH='$ORIGIN'
# pybind11: Pillow derlemesi python modülünü ister; PyPI paketi scikit-build-core gerektirdiği için
# depodaki python dizini ve başlıklar doğrudan site-packages altına kopyalanır.
build_stage pybind11 pybind11-3.1.0.tar.gz bash -ec '
    d="$NOXOS_STAGE/usr/lib/python3.13/site-packages/pybind11"
    install -d "$d"
    cp -a pybind11/*.py pybind11/py.typed "$d/"
    cp -a include "$d/include"
    # Depodaki _version.py sürümü başlıktan okur; wheel paketindeki gibi sabit sürüm yazılır.
    printf "from __future__ import annotations\n\n__version__ = \"3.1.0\"\nversion_info = (3, 1, 0)\n" > "$d/_version.py"
    python3 -c "import sys; sys.path.insert(0, sys.argv[1]); import pybind11; print(pybind11.__version__)" "$NOXOS_STAGE/usr/lib/python3.13/site-packages"
'
build_stage python-pillow pillow-13.0.0.tar.gz pip_install
build_stage python-materialyoucolor materialyoucolor-3.1.0.tar.gz bash -ec '
    MYCP_PURE_PYTHON=1 pip_install
'
# caelestia-cli: saf Python paketi; hatch-vcs yerine doğrudan kurulur.
build_stage caelestia-cli caelestia-cli-1.1.3.tar.gz bash -ec '
    d="$NOXOS_STAGE/usr"
    install -d "$d/lib/python3.13/site-packages" "$d/bin" "$d/share/fish/vendor_completions.d"
    cp -a src/caelestia "$d/lib/python3.13/site-packages/"
    printf "#!/usr/bin/python3\nimport sys\nfrom caelestia import main\nsys.exit(main())\n" > "$d/bin/caelestia"
    chmod 0755 "$d/bin/caelestia"
    install -m0644 completions/caelestia.fish "$d/share/fish/vendor_completions.d/"
'
# Kaynak git deposu değil: sürüm ve revizyon (v2.5.0 etiketinin commit sürümü) açıkça verilir.
build_stage caelestia-shell caelestia-shell-2.5.0.tar.gz cmake_build \
    -DVERSION=2.5.0 -DGIT_REVISION=d999d4878ee4cec134168e60d913714566a8cfa6 \
    -DCMAKE_SKIP_INSTALL_RPATH=OFF -DCMAKE_INSTALL_RPATH='$ORIGIN:$ORIGIN/lib:$ORIGIN/../lib' \
    -DINSTALL_QSCONFDIR=/etc/xdg/quickshell/caelestia
build_stage wl-clipboard wl-clipboard-2.3.0.tar.gz meson_build
build_stage libnotify libnotify-0.8.9.tar.xz meson_build -Dtests=false -Dintrospection=disabled \
    -Dman=false -Dgtk_doc=false -Ddocbook_docs=disabled
build_stage rubik-fonts - bash -ec '
    install -Dm0644 /sources/blfs/rubik-variable-e337a5f6.ttf "$NOXOS_STAGE/usr/share/fonts/rubik/Rubik-Variable.ttf"
'
build_stage cascadia-code-nerd-font - bash -ec '
    mkdir x
    tar -xf /sources/blfs/CascadiaCode-nerd-3.5.1.tar.xz -C x
    install -d "$NOXOS_STAGE/usr/share/fonts/cascadia-nerd"
    install -m0644 x/CaskaydiaCoveNerdFont-*.ttf "$NOXOS_STAGE/usr/share/fonts/cascadia-nerd/"
'
# simde: yalnızca başlık; kitty SIMD hızlandırmalı dize işlemlerini çalışma zamanında işlemci denetimiyle seçer.
build_stage simde simde-0.8.2.tar.gz bash -ec '
    install -d "$NOXOS_STAGE/usr/include"
    cp -a simde "$NOXOS_STAGE/usr/include/simde"
    test -f "$NOXOS_STAGE/usr/include/simde/x86/avx2.h"
'
# kitty kurulum betiği Symbols Nerd Font yazı tipini fc-list ile arar.
build_stage symbols-nerd-font - bash -ec '
    mkdir x
    tar -xf /sources/blfs/NerdFontsSymbolsOnly-3.5.1.tar.xz -C x
    install -d "$NOXOS_STAGE/usr/share/fonts/symbols-nerd"
    install -m0644 x/SymbolsNerdFont-Regular.ttf x/SymbolsNerdFontMono-Regular.ttf "$NOXOS_STAGE/usr/share/fonts/symbols-nerd/"
'
build_stage xxhash xxhash-0.8.4.tar.gz bash -ec '
    make PREFIX=/usr -j"$(mem_jobs)"
    make PREFIX=/usr DESTDIR="$NOXOS_STAGE" install
    rm -f "$NOXOS_STAGE/usr/lib/libxxhash.a"
'
# kitty: sürüm tarball'ı Go modüllerini içerir (vendor); kittens Go ile derlenir. 0.49 ve sonrası gölgelendiriciler
# için slangc (Slang derleyicisi) ister; 0.48.2 son Slang'sız sürümdür.
build_stage kitty kitty-0.48.2.tar.xz bash -ec '
    export GOCACHE=/tmp/kitty-go-cache GOPATH=/tmp/kitty-gopath GOFLAGS=-buildvcs=false
    python3 setup.py linux-package --update-check-interval=0 --libdir-name=lib
    rm -rf /tmp/kitty-go-cache /tmp/kitty-gopath
    install -d "$NOXOS_STAGE/usr"
    cp -a linux-package/. "$NOXOS_STAGE/usr/"
    "$NOXOS_STAGE/usr/bin/kitty" --version
'

# Simge teması: Caelestia başlatıcısı ve uygulama simgeleri için (QS_ICON_THEME hyprland.lua içinde).
build_stage papirus-icon-theme papirus-icon-theme-20260801.tar.gz bash -ec '
    d="$NOXOS_STAGE/usr/share/icons"
    install -d "$d"
    cp -a Papirus Papirus-Dark "$d/"
    test -f "$d/Papirus-Dark/index.theme"
'

touch "$state/group3.done"
printf 'Faz 7 grup 3 (Hyprland, Quickshell, Caelestia) kuruldu.\n'


# =====================================================================================
# Faz 7, grup 4: Helium (Chromium tabanlı hazır ikili) çalışma zamanı kütüphaneleri
# =====================================================================================

build_stage nspr nspr-4.41.tar.gz bash -ec '
    cd nspr
    ./configure --prefix=/usr --with-mozilla --with-pthreads --enable-64bit
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
    rm -f "$NOXOS_STAGE"/usr/bin/{compile-et.pl,prerr.properties}
'
# NSS: serbest (freebl) AVX2/SSE ek varyantları kapalı; sistem zlib ve SQLite kullanılır. Tek iş parçacığı:
# NSS Makefile zinciri paralel derlemede kararsızdır.
build_stage nss nss-3.135.tar.gz bash -ec '
    cd nss
    make -j1 BUILD_OPT=1 USE_64=1 NSPR_INCLUDE_DIR=/usr/include/nspr USE_SYSTEM_ZLIB=1 ZLIB_LIBS=-lz \
        NSS_ENABLE_WERROR=0 NSS_USE_SYSTEM_SQLITE=1 NSS_DISABLE_GTESTS=1 NSS_DISABLE_AVX2=1
    cd ../dist
    d="$NOXOS_STAGE/usr"
    install -d "$d/lib/pkgconfig" "$d/include/nss" "$d/bin"
    install -m0755 Linux*/lib/*.so "$d/lib/"
    install -m0644 Linux*/lib/*.chk "$d/lib/"
    cp -RL public/nss/* private/nss/* "$d/include/nss/"
    chmod 0644 "$d"/include/nss/*
    install -m0755 Linux*/bin/certutil Linux*/bin/pk12util "$d/bin/"
    for f in Linux*/bin/nss-config ../nss/config/nss-config; do [ -f "$f" ] && install -m0755 "$f" "$d/bin/" || true; done
    # nss.pc bu sürümde dist altında üretilmiyor; elle yazılır (Chromium/Helium çalışma zamanı için gerekmez,
    # ama pkg-config ile kullanan paketler için).
    printf "%s\n" "prefix=/usr" "libdir=\${prefix}/lib" "includedir=\${prefix}/include/nss" "" \
        "Name: NSS" "Description: Network Security Services" "Version: 3.135" "Requires: nspr >= 4.41" \
        "Libs: -L\${libdir} -lssl3 -lsmime3 -lnss3 -lnssutil3" "Cflags: -I\${includedir}" \
        > "$d/lib/pkgconfig/nss.pc"
'
# at-spi2-core 2.5x ve sonrası ATK ve atk-bridge de içerir (libatk-1.0, libatk-bridge-2.0, libatspi).
build_stage at-spi2-core at-spi2-core-2.62.2.tar.xz meson_build -Dintrospection=disabled -Ddocs=false
# CUPS: yalnızca istemci kütüphanesi ve başlıklar (Chromium/Helium libcups ister); yazdırma sunucusu sonra.
build_stage cups cups-2.4.21-source.tar.gz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --libdir=/usr/lib --with-rcdir=/tmp/cups-rc \
        --disable-gnutls --disable-avahi --disable-dbus --disable-systemd --disable-libusb
    make -C cups -j"$(mem_jobs)"
    make -C cups BUILDROOT="$NOXOS_STAGE" install-headers install-libs
    install -Dm0755 cups-config "$NOXOS_STAGE/usr/bin/cups-config"
'

# Helium: Chromium tabanlı hazır ikili (imputnet/helium-linux). Kaynaktan derleme saatler sürer; ikili /usr/lib/helium
# altına kurulur, /usr/bin/helium sarmalayıcıya bağlanır. Kum havuzu (sandbox) için chrome-sandbox yok: kullanıcı
# ad alanları (user namespaces) kullanılır. Sürüm ve sha256 manifestte sabit; GPG imzası (351601AD01D6378E) açık.
build_stage helium helium-0.22.7.1-x86_64_linux.tar.xz bash -ec '
    d="$NOXOS_STAGE/usr/lib/helium"
    install -d "$d" "$NOXOS_STAGE/usr/bin" "$NOXOS_STAGE/usr/share/applications" "$NOXOS_STAGE/usr/share/pixmaps"
    cp -a . "$d/"
    ln -s ../lib/helium/helium-wrapper "$NOXOS_STAGE/usr/bin/helium"
    install -m0644 helium.desktop "$NOXOS_STAGE/usr/share/applications/helium.desktop"
    install -m0644 product_logo_256.png "$NOXOS_STAGE/usr/share/pixmaps/helium.png"
    rm -f "$d/helium.desktop" "$d/chromedriver"
    "$d/helium" --version
'

# Hyprland arayüz araçları (hyprland-guiutils: izin/uyarı diyalogları; hyprtoolkit'e dayanır).
build_stage hyprtoolkit hyprtoolkit-0.8.0.tar.gz cmake_build
build_stage hyprland-guiutils hyprland-guiutils-0.2.2.tar.gz cmake_build

# Thunar (dosya yöneticisi): GTK3 ve Xfce kütüphaneleri. X11 ve Wayland arka uçları açık, Broadway kapalı.
build_stage gtk3 gtk+-3.24.43.tar.xz meson_build -Dintrospection=false -Dgtk_doc=false -Dman=false     -Ddemos=false -Dexamples=false -Dtests=false -Dbroadway_backend=false -Dcolord=no -Dprint_backends=file,lpr
build_stage libxfce4util libxfce4util-4.20.1.tar.bz2 xfce_autotools
build_stage xfconf xfconf-4.20.0.tar.bz2 xfce_autotools
build_stage libxfce4ui libxfce4ui-4.20.2.tar.bz2 xfce_autotools --disable-glade --disable-gladeui2
build_stage exo exo-4.20.0.tar.bz2 xfce_autotools
build_stage thunar thunar-4.20.10.tar.bz2 xfce_autotools

# mpv (medya oynatıcı): ffmpeg (LGPL, OpenSSL ile https), libass, libplacebo. X11 kapalı, yalnızca Wayland.
build_stage libass libass-0.17.5.tar.xz bash -ec '
    ./configure --prefix=/usr --disable-static
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage ffmpeg ffmpeg-9.0.3.tar.xz bash -ec '
    ./configure --prefix=/usr --enable-shared --disable-static --disable-doc --disable-debug         --enable-vaapi --enable-libdrm --enable-openssl --enable-version3
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
'
# libplacebo: sürüm arşivi git alt modüllerini (glad, jinja, fast_float...) içermez; arşiv yerelde
# `git clone --recursive` ile üretilip sha256 ile sabitlenmiştir.
build_stage libplacebo libplacebo-7.387.0.tar.gz meson_build -Ddemos=false -Dtests=false -Dd3d11=disabled     -Dunwind=disabled
build_stage mpv mpv-0.42.0.tar.gz meson_build -Dx11=disabled -Dlua=luajit -Dmanpage-build=disabled     -Dhtml-build=disabled -Dpdf-build=disabled -Dtests=false

# Calamares (kurucu): Qt Linguist araçları, KDE Frameworks 6 alt kümesi, polkit-qt, kpmcore (bölümleme), yaml-cpp.
# libpwquality (cracklib gerektirir) sonraya kaldı; Calamares onsuz derlenir (parola kalite denetimi kapalı).
build_stage qt6-qttools qttools-everywhere-src-6.12.1.tar.xz qt_module -DFEATURE_clang=OFF -DFEATURE_qdoc=OFF     -DFEATURE_assistant=OFF -DFEATURE_designer=OFF -DFEATURE_pixeltool=OFF -DFEATURE_distancefieldgenerator=OFF
build_stage extra-cmake-modules extra-cmake-modules-6.32.0.tar.xz kf6_build -DBUILD_HTML_DOCS=OFF -DBUILD_MAN_DOCS=OFF
build_stage kcoreaddons kcoreaddons-6.32.0.tar.xz kf6_build
build_stage ki18n ki18n-6.32.0.tar.xz kf6_build
build_stage kconfig kconfig-6.32.0.tar.xz kf6_build
build_stage kwidgetsaddons kwidgetsaddons-6.32.0.tar.xz kf6_build
build_stage polkit-qt polkit-qt-1-0.201.1.tar.xz cmake_build -DQT_MAJOR_VERSION=6 -DBUILD_TESTING=OFF
build_stage yaml-cpp yaml-cpp-0.9.0.tar.gz cmake_build -DYAML_BUILD_SHARED_LIBS=ON -DYAML_CPP_BUILD_TESTS=OFF     -DYAML_CPP_BUILD_TOOLS=OFF
build_stage kpmcore kpmcore-26.08.3.tar.xz kf6_build
build_stage calamares calamares-3.3.14.tar.gz cmake_build -DWITH_QT6=ON -DBUILD_TESTING=OFF -DINSTALL_CONFIG=ON     -DSKIP_MODULES="webview interactiveterminal tracking plasmalnf"

# Kurulu sistemin initramfs'i (Calamares `dracut` modülü): cpio ve dracut-ng. Belgeler kapalı (asciidoc yok).
build_stage cpio cpio-2.15.tar.bz2 bash -ec '
    CFLAGS="-O2 -std=gnu17" ./configure --prefix=/usr --disable-static --enable-mt --with-rmt=/usr/libexec/rmt
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
'
build_stage dracut dracut-ng-113.tar.gz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --disable-documentation
    make -j"$(mem_jobs)"
    make DESTDIR="$NOXOS_STAGE" install
'

# GRUB x86_64-efi: Faz 4 yalnızca i386-pc kurar; UEFI kurulumu (grub-install --target=x86_64-efi) için platform
# dizini ayrı derlenir. Yalnızca /usr/lib/grub/x86_64-efi sahneye alınır (araçlar Faz 4 derlemesinden gelir).
build_stage grub-efi grub-2.12.tar.xz bash -ec '
    unset CFLAGS CPPFLAGS CXXFLAGS LDFLAGS
    echo depends bli part_gpt > grub-core/extra_deps.lst
    ./configure --prefix=/usr --sysconfdir=/etc --disable-efiemu --disable-werror --with-platform=efi --target=x86_64
    make -j1
    tmp=$(mktemp -d)
    make DESTDIR="$tmp" install
    install -d "$NOXOS_STAGE/usr/lib/grub"
    cp -a "$tmp/usr/lib/grub/x86_64-efi" "$NOXOS_STAGE/usr/lib/grub/"
    rm -rf "$tmp"
'

# Ekran kilidi, bosta kalma yoneticisi ve ekran goruntusu araclari.
build_stage hyprlock hyprlock-0.9.8.tar.gz cmake_build
build_stage hypridle hypridle-0.1.8.tar.gz cmake_build
build_stage hyprlock-pam - bash -ec '
    install -d "$NOXOS_STAGE/etc/pam.d"
    printf "auth     include        system-auth
account  include        system-account
" > "$NOXOS_STAGE/etc/pam.d/hyprlock"
'
build_stage grim grim-1.4.0.tar.gz meson_build
build_stage slurp slurp-1.5.0.tar.gz meson_build
# swappy meson.build git deposu olmayan kaynak ağacında `git rev-parse` ile düşer; git aramasını kapat.
swappy_build() {
    sed -i "s/^git = find_program.*/git = find_program('git-yok-nox', native: true, required: false)/" meson.build
    meson_build -Dman-pages=disabled -Dwerror=false "$@"
}
build_stage swappy swappy-1.8.0.tar.gz swappy_build

# Calamares unpackfs, canlı SquashFS imajını unsquashfs ile açar.
build_stage squashfs-tools squashfs-tools-4.7.5.tar.gz bash -ec '
    cd squashfs-tools
    opts="LZO_SUPPORT=0 XZ_SUPPORT=1 ZSTD_SUPPORT=1 LZ4_SUPPORT=1 COMP_DEFAULT=zstd"
    make -j"$(mem_jobs)" $opts
    install -d "$NOXOS_STAGE/usr/bin"
    install -m0755 unsquashfs mksquashfs "$NOXOS_STAGE/usr/bin/"
    ln -sf unsquashfs "$NOXOS_STAGE/usr/bin/sqfscat"
    ln -sf mksquashfs "$NOXOS_STAGE/usr/bin/sqfstar"
    "$NOXOS_STAGE/usr/bin/unsquashfs" -version | head -1
'

# Calamares unpackfs, açılan dosyaları hedefe rsync ile kopyalar.
build_stage rsync rsync-3.5.2.tar.gz bash -ec '
    ./configure --prefix=/usr --sysconfdir=/etc --disable-openssl --disable-lz4 --disable-md2man --disable-idn
    make -j"$(mem_jobs)"
    make install
    rsync --version | head -1
'

# fastfetch: sistem bilgisi (terminal açılışında noxos-fastfetch çağırır). Kütüphaneleri çalışma zamanında yükler
# (dlopen), bu yüzden yalnız bulunan sistem kütüphaneleriyle çalışır; test ve flashfetch derlenmez.
build_stage fastfetch fastfetch-2.72.0.tar.gz cmake_build -DBUILD_TESTS=OFF -DBUILD_FLASHFETCH=OFF
touch "$state/group4.done"
printf 'Faz 7 grup 4 (Helium çalışma zamanı kütüphaneleri) kuruldu.\n'
