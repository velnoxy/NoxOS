#!/bin/bash
# Derleme kökündeki ELF dosyalarında taban x86-64 işlemcide çalışmayan komutları (AVX/AVX2/AVX-512,
# BMI1/BMI2, ADX) arar. GMP ve libffi bu yüzden QEMU'da SIGILL verdi (bkz. ROADMAP H-01).
#
# Kullanım: scan-cpu-instructions.sh KÖK_DİZİN [ÇIKTI_DOSYASI]
# Çıkış kodu: izin listesinde olmayan bir dosya bulunursa 1.
#
# Not: glibc, OpenSSL, zlib gibi kütüphaneler komutları çalışma zamanında işlemci denetimiyle (ifunc/cpuid)
# seçer; bunlarda AVX bulunması normaldir ve izin listesindedir. Listeye yeni bir dosya eklemeden önce
# kodun işlemci denetimi arkasında olduğunu doğrulayın. coreutils (cksum, wc), gzip, zstd, libitm,
# statik glibc içeren ldconfig/sln ve grub araçları ile PipeWire SPA ses modülleri (audioconvert, audiomixer, filter-graph, spa-resample)
# da çalışma zamanında işlemci denetimi yapar; SPA modülleri QEMU taban işlemcisinde VM testinde yüklenip çalıştı.
# Rust (rustc, cargo, std, netavark) ve Go (go araçları, podman) çalışma zamanları CPU özelliklerini denetler:
# rustc ve go VM testinde taban işlemcide program derleyip çalıştırdı. libLLVM komut seçimini işlemciye göre yapar.
# passt.avx2, pasta'nın yalnızca AVX2'li işlemcide seçtiği ayrı ikilidir; llvm-exegesis bilerek komut ölçer.
# Qt6 (Core/Gui *_avx2 varyantları, qsimd çalışma zamanı seçimi), libjpeg-turbo (jsimd), xxHash (XXH dispatch),
# librsvg/rsvg-convert ve cargo-c (Rust: zune-jpeg, simdutf8, memchr is_x86_feature_detected), kitty
# (base64_*_avx2, utf8_*_256 işlemci denetimiyle seçilir) ve kitten (Go çalışma zamanı) aynı biçimde güvenlidir.
# Helium (Chromium: Skia, V8, libyuv, dav1d çalışma zamanı işlemci denetimiyle SIMD seçer): VM testinde (QEMU taban
# işlemci, qemu64) başsız açılıp sayfa oluşturdu (chk_helium). NSS freebl AVX2'yi NSS_DISABLE_AVX2 ile kapalı derlenir.
# ffmpeg (libav*, libsw*) ve libass SIMD yollarını çalışma zamanında av_get_cpu_flags/ass_has_ ile seçer; mpv VM testinde
# (QEMU taban işlemci) lavfi test kaynağını çözüp oynattı (chk_apps).
# Mesa: AVX yalnızca BLAKE3 (_blake3_hash_many_avx2/avx512, cpuid ile seçilir; gölgelendirici önbelleği) ve
# AMD addrlib *_AVX2 şablonlarında; bindgen/cbindgen: memchr ve aho_corasick çalışma zamanı denetimi.
set -euo pipefail
export LC_ALL=C

root=${1:?Kullanım: scan-cpu-instructions.sh KÖK_DİZİN [ÇIKTI_DOSYASI]}
out=${2:-/dev/stdout}
[[ -d $root/usr ]] || { echo "[HATA] $root/usr yok." >&2; exit 2; }
command -v objdump >/dev/null || { echo "[HATA] objdump gerekli." >&2; exit 2; }

# İşlemci denetimi arkasında çalışma zamanı seçimi yapan, bilinen kütüphaneler.
allow='(/(ld-linux-x86-64\.so|libc\.so|libm\.so|libmvec\.so|libpthread|libcrypto\.so|libz\.so|libzstd\.so|liblzma\.so|libxxhash\.so|libcrypt\.so|libgcc_s\.so|libstdc\+\+\.so|libssl\.so|libbz2\.so|libgcrypt\.so|libsodium\.so|libcap\.so|libseccomp\.so|libpcre2-[0-9]+\.so|libgmp\.so|libffi\.so|libunistring\.so|libreadline\.so|libisl\.so|libmpfr\.so|libmpc\.so|libitm\.so)|/spa-0\.2/(audioconvert|audiomixer|filter-graph)/|/usr/bin/spa-resample$|/usr/bin/(cksum|wc|gzip|zstd)$|/usr/s?bin/(ldconfig|sln)$|/usr/s?bin/grub-|/usr/lib/go/|/usr/lib/(libLLVM\.so|librustc_driver-|rustlib/)|/usr/bin/(cargo|cargo-fmt|clippy-driver|rustfmt|podman|passt\.avx2|llvm-exegesis)$|/usr/libexec/podman/|/usr/lib/(libgallium-[0-9.]+\.so|libvulkan_[a-z_]+\.so|libEGL_mesa\.so|libGLX_mesa\.so|gbm/dri_gbm\.so)|/usr/bin/(bindgen|cbindgen|cargo-capi|cargo-cbuild|cargo-cinstall|cargo-ctest|rsvg-convert|xxhsum|kitten)$|/usr/lib/(libQt6Core|libQt6Gui)\.so|/usr/lib/(libjpeg|libturbojpeg)\.so|/usr/lib/librsvg-2\.so|/usr/lib/kitty/kitty/fast_data_types\.so|/usr/lib/helium/(helium|helium_crashpad_handler)|/usr/lib/libfreebl.*\.so|/usr/lib/libnss.*\.so|/usr/lib/(libass|libavcodec|libavfilter|libavutil|libswresample|libswscale)\.so[.0-9]*)'

scan_one() {
    f=$1
    # ELF mi? (ilk 4 bayt)
    [[ $(head -c4 -- "$f" 2>/dev/null | od -An -tx1 | tr -d ' \n') == 7f454c46 ]] || return 0
    n=$(objdump -d --no-show-raw-insn -- "$f" 2>/dev/null |
        grep -Ecw '(ymm[0-9]+|zmm[0-9]+|mulx|adcx|adox|shlx|shrx|sarx|rorx|bzhi|pdep|pext|andn|blsi|blsr|blsmsk|vzeroupper)' || true)
    [[ ${n:-0} -gt 0 ]] && printf '%s\t%s\n' "$n" "${f#"$ROOT_STRIP"}"
    return 0
}
export -f scan_one
export ROOT_STRIP=$root

tmp=$(mktemp)
trap 'rm -f -- "$tmp"' EXIT
find "$root/usr" -xdev -type f \( -perm -u+x -o -name '*.so*' -o -name '*.a' -o -name '*.o' \) \
    -not -path "$root/usr/share/*" -not -path "$root/usr/lib/modules/*" -not -path "$root/usr/src/*" -print0 |
    xargs -0 -r -n1 -P "$(nproc)" bash -c 'scan_one "$0"' | sort -k2 > "$tmp"

unexpected=0
{
    echo "# CPU komut taraması: $root"
    echo "# durum<TAB>sayı<TAB>dosya   (ALLOW = çalışma zamanı işlemci denetimi bilinen kütüphane)"
    while IFS=$'	' read -r count file; do
        if [[ $file =~ $allow ]]; then
            printf 'ALLOW	%s	%s
' "$count" "$file"
        else
            printf 'CHECK	%s	%s
' "$count" "$file"
        fi
    done < "$tmp"
} > "$tmp.report"
cat -- "$tmp.report" > "$out"
unexpected=$(grep -c '^CHECK' "$tmp.report" || true)
rm -f -- "$tmp.report"
echo "İzin listesi dışı dosya sayısı: $unexpected" >&2
[[ $unexpected == 0 ]]
