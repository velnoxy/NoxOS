#!/bin/bash
set -euo pipefail
set +h

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID != 0 && ${LFS:-} == /* && $LFS != / && ${LFS_TGT:-} == x86_64-noxos-linux-gnu ]] ||
    die 'Betik 01-prepare-env.sh shell üzerinden derleme kullanıcısıyla çalıştırılmalı.'
[[ -f $LFS/.noxos-build-root && $(<"$LFS/.noxos-build-root") == "$EUID" ]] ||
    die 'Hazırlanmış NoxOS derleme kökü bulunamadı.'
[[ $# == 0 || ( $# == 1 && $1 == --verify ) ]] || die 'Kullanım: 02-build-toolchain.sh [--verify]'

scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
sources=$LFS/sources
manifest=$scripts/../sources/lfs-12.4-systemd
state=$sources/.toolchain
gcc=$LFS/tools/bin/$LFS_TGT-gcc
readelf=$LFS/tools/bin/$LFS_TGT-readelf
loader=$LFS/lib64/ld-linux-x86-64.so.2
mkdir -p -- "$state"
exec 9> "$state/lock"
flock -n 9 || die 'Bu kökte başka bir çapraz derleme çalışıyor.'

verify_toolchain() (
    probe=$(mktemp -d -- "$state/probe.XXXXXXXX")
    trap 'rm -rf -- "$probe"' EXIT
    [[ $("$gcc" -dumpmachine) == "$LFS_TGT" && $("$gcc" -print-sysroot) == "$LFS" ]]
    printf '#include <stdio.h>\nint main(void) { puts("NoxOS C"); }\n' > "$probe/c.c"
    printf '#include <iostream>\nint main() { std::cout << "NoxOS C++\\n"; }\n' > "$probe/cxx.cc"
    "$gcc" -Wl,-t "$probe/c.c" -o "$probe/c" > "$probe/c-link.log" 2>&1 ||
        { cat "$probe/c-link.log" >&2; exit 1; }
    "$LFS/tools/bin/$LFS_TGT-g++" -Wl,-t "$probe/cxx.cc" -o "$probe/cxx" > "$probe/cxx-link.log" 2>&1 ||
        { cat "$probe/cxx-link.log" >&2; exit 1; }
    for language in c cxx; do
        "$readelf" -h "$probe/$language" > "$probe/elf-header"
        "$readelf" -l "$probe/$language" > "$probe/elf-program"
        grep -Eq 'Class: +ELF64' "$probe/elf-header"
        grep -Eq 'Machine: +Advanced Micro Devices X86-64' "$probe/elf-header"
        grep -F '[Requesting program interpreter: /lib64/ld-linux-x86-64.so.2]' "$probe/elf-program"
        grep -F "$LFS/" "$probe/$language-link.log" | grep -E '/S?crt1\.o$'
        "$loader" --inhibit-cache --library-path "$LFS/usr/lib" --list "$probe/$language" > "$probe/libs"
        awk -v sysroot="$LFS/" '$2 == "=>" && index($3, sysroot) != 1 { exit 1 }' "$probe/libs"
        grep -F "libc.so.6 => $LFS/" "$probe/libs"
        if [[ $language == cxx ]]; then grep -F "libstdc++.so.6 => $LFS/" "$probe/libs"; fi
    done
    [[ $("$loader" --inhibit-cache --library-path "$LFS/usr/lib" "$probe/c") == 'NoxOS C' ]]
    [[ $("$loader" --inhibit-cache --library-path "$LFS/usr/lib" "$probe/cxx") == 'NoxOS C++' ]]
    printf 'NoxOS C ve C++ programları hedef yükleyici ve kitaplıklarla çalıştı.\n'
)

if [[ ${1:-} == --verify ]]; then
    verify_toolchain
    exit
fi

bash "$scripts/00-check-host.sh" --require-tested-toolchain
python3 -B "$scripts/verify-sources.py" --verify-dir "$sources" --toolchain-only

build_stage() {
    local stage=$1 archive=$2
    shift 2
    local source=${archive%.tar.*}
    tar -xf "$sources/$archive"
    cd -- "$source"

    case $stage in
        binutils-pass1)
            mkdir build && cd build
            ../configure --prefix="$LFS/tools" --target="$LFS_TGT" --with-sysroot="$LFS" \
                --disable-nls --enable-gprofng=no --disable-werror \
                --enable-new-dtags --enable-default-hash-style=gnu
            make
            make install
            ;;
        gcc-pass1)
            local dependency package
            for dependency in "$@"; do
                tar -xf "$sources/$dependency"
                package=${dependency%.tar.*}
                mv -- "$package" "${package%%-*}"
            done
            sed -i '/m64=/s/lib64/lib/' gcc/config/i386/t-linux64
            mkdir build && cd build
            ../configure --target="$LFS_TGT" --prefix="$LFS/tools" --with-glibc-version=2.42 \
                --with-sysroot="$LFS" --with-newlib --without-headers --enable-default-pie \
                --enable-default-ssp --disable-nls --disable-shared --disable-multilib \
                --disable-threads --disable-libatomic --disable-libgomp --disable-libquadmath \
                --disable-libssp --disable-libvtv --disable-libstdcxx --enable-languages=c,c++
            make
            make install
            local gcc_library
            gcc_library=$("$gcc" -print-libgcc-file-name)
            [[ $gcc_library == "$LFS/tools/"* ]] || die 'GCC kitaplığı hedef araç dizininde bulunamadı.'
            cat ../gcc/{limitx,glimits,limity}.h > "${gcc_library%/*}/include/limits.h"
            ;;
        linux-api-headers)
            make mrproper
            make headers
            find usr/include -type f ! -name '*.h' -delete
            cp -R usr/include "$LFS/usr/"
            ;;
        glibc)
            ln -sfn ../lib/ld-linux-x86-64.so.2 "$loader"
            ln -sfn ../lib/ld-linux-x86-64.so.2 "$LFS/lib64/ld-lsb-x86-64.so.3"
            patch -Np1 -i "$sources/$1"
            mkdir build && cd build
            printf 'rootsbindir=/usr/sbin\n' > configparms
            ../configure --prefix=/usr --host="$LFS_TGT" --build="$(../scripts/config.guess)" \
                --disable-nscd libc_cv_slibdir=/usr/lib --enable-kernel=5.4
            make
            make DESTDIR="$LFS" install
            sed -i '/RTLDLIST=/s@/usr@@g' "$LFS/usr/bin/ldd"
            ;;
        libstdcxx-pass1)
            mkdir build && cd build
            ../libstdc++-v3/configure --host="$LFS_TGT" --build="$(../config.guess)" --prefix=/usr \
                --disable-multilib --disable-nls --disable-libstdcxx-pch \
                --with-gxx-include-dir="/tools/$LFS_TGT/include/c++/${source#gcc-}"
            make
            make DESTDIR="$LFS" install
            rm -f -- "$LFS/usr/lib/"lib{stdc++,stdc++exp,stdc++fs,supc++}.la
            ;;
        *) die "Bilinmeyen derleme aşaması: $stage" ;;
    esac
}

verify_stage() {
    case $1 in
        binutils-pass1) "$LFS/tools/bin/$LFS_TGT-ld" --version; "$readelf" --version ;;
        gcc-pass1) [[ $("$gcc" -dumpmachine) == "$LFS_TGT" && -x $LFS/tools/bin/$LFS_TGT-g++ ]] ;;
        linux-api-headers) [[ -f $LFS/usr/include/linux/version.h && -f $LFS/usr/include/asm/unistd.h ]] ;;
        glibc) [[ -x $loader && -f $LFS/usr/lib/libc.so.6 && -f $LFS/usr/lib/Scrt1.o ]] ;;
        libstdcxx-pass1) verify_toolchain ;;
        *) return 1 ;;
    esac
}

while read -r -a fields; do
    stage=${fields[0]:-}
    [[ -n $stage ]] || continue
    if [[ -f $state/$stage.done ]]; then
        verify_stage "$stage" > "$state/$stage.verify.log" 2>&1
        printf '[TAMAM] %s daha önce derlendi ve yeniden doğrulandı.\n' "$stage"
        continue
    fi
    work=$(mktemp -d -- "$state/$stage.XXXXXXXX")
    printf 'Derleniyor: %s (günlük: %s/%s.log)\n' "$stage" "$state" "$stage"
    (
        cd -- "$work"
        build_stage "$stage" "${fields[@]:1}"
        verify_stage "$stage"
    ) < /dev/null > "$state/$stage.log" 2>&1
    printf '%s\n' "$(date -u +%FT%TZ)" > "$state/$stage.done"
    rm -rf -- "$work"
    printf '[TAMAM] %s\n' "$stage"
done < "$manifest/toolchain-order.txt"
