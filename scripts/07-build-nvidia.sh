#!/bin/bash
# NVIDIA sürücüsünü (açık çekirdek modülleri + kapalı kullanıcı alanı) NoxOS çekirdeğine karşı derler ve
# bir hazırlık kökü (STAGE) üretir. Tek kaynak: NVIDIA'nın resmi .run arşivi; modül kaynağı (kernel-open) ve
# kullanıcı alanı aynı sürümden gelir, böylece uyuşmazlık olmaz. Turing (RTX 20 / GTX 16) ve sonrası içindir.
# Çekirdek 06-build-kernel.sh ile aynı çıktı dizininden gelir (kaynak + obj); modüller o çekirdeğin
# .config ve Module.symvers dosyasına karşı derlenir, çekirdek yeniden derlenince bu betik yeniden çalışmalıdır.
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID != 0 && $(uname -sm) == 'Linux x86_64' ]] || die 'Ayrıcalıksız Linux x86_64 derleme kullanıcısı gerekli.'
[[ $# == 3 ]] || die 'Kullanım: 07-build-nvidia.sh ÇEKİRDEK_ÇIKTI NVIDIA.run HAZIRLIK_KÖKÜ'
kernel_out=$(realpath -e -- "$1")
runfile=$(realpath -e -- "$2")
stage=$(realpath -m -- "$3")
[[ $stage != / && $stage != "$kernel_out" ]] || die 'Geçersiz hazırlık kökü.'

scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
manifest=$scripts/../sources/noxos-blfs-manifest.json
version=620.73.04
kver=6.16.1
release=$kver-noxos
src=$kernel_out/linux-$kver
obj=$kernel_out/obj
[[ -d $src && -f $obj/Module.symvers && -f $obj/.config ]] || die "Derlenmiş çekirdek bulunamadı: $kernel_out"
[[ $(make -C "$src" O="$obj" -s --no-print-directory kernelrelease) == "$release" ]] || die 'Çekirdek sürümü beklenenle uyuşmuyor.'

expected=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["packages"]["nvidia-open"]["sha256"])' "$manifest")
actual=$(sha256sum < "$runfile")
[[ ${actual%% *} == "$expected" ]] || die 'NVIDIA .run dosyasının SHA-256 değeri manifestle uyuşmuyor.'

work=$(mktemp -d -- "${TMPDIR:-/tmp}/noxos-nvidia.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
printf 'NVIDIA %s açılıyor...\n' "$version"
sh "$runfile" --extract-only --target "$work/x" > /dev/null
x=$work/x
[[ -d $x/kernel-open && -f $x/nvidia-smi ]] || die 'Beklenmeyen .run içeriği.'

# Çekirdek tarafı: kernel-open kendi Makefile'ı ile derlenir (SYSSRC/SYSOUT: çekirdek kaynağı ve obj dizini).
# Doğrudan "make M=..." Kbuild'i hiçbir şey derlemeden bitirir; bu yüzden NVIDIA'nın Makefile'ı kullanılır.
jobs=${NOXOS_KERNEL_JOBS:-$(nproc)}
[[ $jobs =~ ^[1-9][0-9]*$ ]] || die 'NOXOS_KERNEL_JOBS pozitif bir sayı olmalı.'
log=$stage.log
printf 'Modüller derleniyor (günlük: %s)\n' "$log"
mkdir -p -- "$stage"
rm -rf -- "$stage/lib" "$stage/usr"
if ! make -C "$x/kernel-open" modules SYSSRC="$src" SYSOUT="$obj" -j "$jobs" > "$log" 2>&1; then
    tail -n 40 "$log" >&2
    die 'NVIDIA modülleri derlenemedi.'
fi
# nvidia-peermem (RDMA) alınmaz.
moddir=$stage/lib/modules/$release/extra
install -d -m 0755 "$moddir"
for m in nvidia nvidia-modeset nvidia-drm nvidia-uvm; do
    [[ -f $x/kernel-open/$m.ko ]] || die "Modül üretilmedi: $m.ko"
    install -m 0644 -- "$x/kernel-open/$m.ko" "$moddir/$m.ko"
done
# Her modül çekirdek sürümüyle aynı vermagic taşımalı.
for m in "$moddir"/*.ko; do
    [[ $(grep -a -o "vermagic=[^ ]*" "$m" | head -1) == "vermagic=$release" ]] || die "vermagic uyuşmuyor: $m"
done

# Kullanıcı alanı. libglvnd (EGL, GL, GLX, OpenGL, OpenCL yükleyicileri) NoxOS'un kendi libglvnd'sinden gelir;
# NVIDIA'nın kopyaları, X11 (xcb/xlib/glxserver/gtk) ve 32-bit parçalar alınmaz.
lib=$stage/usr/lib
install -d -m 0755 "$lib"
shopt -s nullglob
for f in "$x"/lib*.so*; do
    n=${f##*/}
    case $n in
        libEGL.so*|libGL.so*|libGLESv1_CM.so*|libGLESv2.so*|libGLX.so*|libGLdispatch.so*|libOpenGL.so*|libOpenCL.so*) continue ;;
        libglvnd_install_checker|libglxserver_nvidia*|libnvidia-egl-xcb*|libnvidia-egl-xlib*|libnvidia-gtk*) continue ;;
    esac
    install -m 0755 -- "$f" "$lib/$n"
done
shopt -u nullglob
# soname bağlantıları (libGLX_nvidia.so.0, libcuda.so.1, libnvidia-egl-gbm.so.1 ...) ELF SONAME alanından.
for f in "$lib"/lib*.so.*; do
    [[ -L $f ]] && continue
    soname=$(readelf -d "$f" 2>/dev/null | sed -n 's/.*(SONAME).*\[\(.*\)\]/\1/p')
    [[ -n $soname && $soname != "${f##*/}" ]] && ln -sfn -- "${f##*/}" "$lib/$soname"
done

# GBM arka ucu: Mesa'nın libgbm'i, DRM sürücü adına göre /usr/lib/gbm/<ad>_gbm.so dosyasını yükler (nvidia-drm ->
# nvidia-drm_gbm.so). Bağlantı olmadan Wayland derleyicisi (Hyprland/aquamarine) NVIDIA üzerinde arabellek ayıramaz.
install -d -m 0755 "$lib/gbm"
ln -sfn ../libnvidia-allocator.so.1 "$lib/gbm/nvidia-drm_gbm.so"
[[ -e $lib/libnvidia-allocator.so.1 ]] || die 'libnvidia-allocator.so.1 yok.'

bin=$stage/usr/bin
install -d -m 0755 "$bin"
for b in nvidia-smi nvidia-persistenced nvidia-powerd nvidia-cuda-mps-control nvidia-cuda-mps-server nvidia-debugdump; do
    install -m 0755 -- "$x/$b" "$bin/$b"
done
install -m 4755 -- "$x/nvidia-modprobe" "$bin/nvidia-modprobe"

# GSP donanım yazılımı: kapalı sürücü sürüm dizininden okur (nouveau'nun nvidia/<çip>/gsp dizininden ayrı).
install -d -m 0755 "$stage/usr/lib/firmware/nvidia/$version"
install -m 0644 -- "$x"/firmware/*.bin "$stage/usr/lib/firmware/nvidia/$version/"

# Sürücü tanımları: EGL (glvnd), harici platformlar (Wayland, GBM), Vulkan ICD ve katmanı.
install -d -m 0755 "$stage/usr/share/glvnd/egl_vendor.d" "$stage/usr/share/egl/egl_external_platform.d" \
    "$stage/usr/share/vulkan/icd.d" "$stage/usr/share/vulkan/implicit_layer.d"
install -m 0644 -- "$x/10_nvidia.json" "$stage/usr/share/glvnd/egl_vendor.d/10_nvidia.json"
for j in 09_nvidia_wayland2 10_nvidia_wayland 15_nvidia_gbm; do
    install -m 0644 -- "$x/$j.json" "$stage/usr/share/egl/egl_external_platform.d/$j.json"
done
install -m 0644 -- "$x/nvidia_icd.json" "$stage/usr/share/vulkan/icd.d/nvidia_icd.json"
install -m 0644 -- "$x/nvidia_layers.json" "$stage/usr/share/vulkan/implicit_layer.d/nvidia_layers.json"

# Uyku/uyanma: birimler ve betik.
install -d -m 0755 "$stage/usr/lib/systemd/system" "$stage/usr/lib/systemd/system-sleep" "$stage/usr/share/dbus-1/system.d"
cp -a -- "$x"/systemd/system/. "$stage/usr/lib/systemd/system/"
install -m 0755 -- "$x/systemd/nvidia-sleep.sh" "$bin/nvidia-sleep.sh"
cp -a -- "$x"/systemd/system-sleep/. "$stage/usr/lib/systemd/system-sleep/"
install -m 0644 -- "$x/nvidia-dbus.conf" "$stage/usr/share/dbus-1/system.d/nvidia-dbus.conf"

# Melez grafik: yalnızca istenen uygulamayı NVIDIA'ya yönlendirir (masaüstü iGPU'da kalır).
cat > "$bin/prime-run" <<'EOF'
#!/bin/sh
# NVIDIA GPU'ya yönlendirilmiş (PRIME render offload) olarak çalıştırır: prime-run KOMUT [ARGÜMAN...]
export __NV_PRIME_RENDER_OFFLOAD=1
export __VK_LAYER_NV_optimus=NVIDIA_only
export __GLX_VENDOR_LIBRARY_NAME=nvidia
exec "$@"
EOF
chmod 0755 "$bin/prime-run"

install -D -m 0644 -- "$x/LICENSE" "$stage/usr/share/licenses/nvidia/LICENSE"
printf '%s\n' "$version" > "$stage/usr/share/licenses/nvidia/VERSION"
printf 'NVIDIA %s hazır: %s (%s modül, %s kütüphane)\n' "$version" "$stage" \
    "$(find "$moddir" -name '*.ko' | wc -l)" "$(find "$lib" -maxdepth 1 -name 'lib*.so.*' ! -type l | wc -l)"
