#!/bin/bash
set -euo pipefail
set +h

[[ $# == 0 ]] || { printf 'Kullanım: 03-build-temporary-tools.sh\n' >&2; exit 1; }
scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
bash "$scripts/02-build-toolchain.sh" --verify

sources=$LFS/sources
state=$sources/.temporary-tools
loader=$LFS/lib64/ld-linux-x86-64.so.2
mkdir -p -- "$state"
exec 9> "$state/lock"
flock -n 9 || { printf 'Bu kökte başka bir geçici araç derlemesi çalışıyor.\n' >&2; exit 1; }
plan=$scripts/../sources/lfs-12.4-systemd/temporary-tools-order.txt
python3 -B "$scripts/verify-sources.py" --verify-dir "$sources"

configure_target() {
    local guess=$1
    shift
    ./configure --prefix=/usr --host="$LFS_TGT" --build="$("$guess")" "$@"
}

build_stage() {
    local stage=$1 archive=$2
    shift 2
    local source=${archive%.tar.*}
    source=${source%.tgz}
    tar -xf "$sources/$archive"
    cd -- "$source"
    local build_options=()

    case $stage in
        m4|grep|make|patch|sed|tar)
            configure_target ./build-aux/config.guess
            ;;
        ncurses)
            mkdir build
            (
                cd build
                ../configure --prefix="$LFS/tools" AWK=gawk
                make -C include
                make -C progs tic
                install progs/tic "$LFS/tools/bin/"
            )
            configure_target ./config.guess --mandir=/usr/share/man --with-manpage-format=normal \
                --with-shared --without-normal --with-cxx-shared --without-debug --without-ada \
                --disable-stripping AWK=gawk
            ;;
        bash) configure_target ./support/config.guess --without-bash-malloc ;;
        coreutils)
            configure_target ./build-aux/config.guess --enable-install-program=hostname \
                --enable-no-install-program=kill,uptime
            ;;
        diffutils) configure_target ./build-aux/config.guess gl_cv_func_strcasecmp_works=y ;;
        file)
            mkdir build
            (
                cd build
                ../configure --disable-bzlib --disable-libseccomp --disable-xzlib --disable-zlib
                make
            )
            configure_target ./config.guess
            build_options=("FILE_COMPILE=$PWD/build/src/file")
            ;;
        findutils) configure_target ./build-aux/config.guess --localstatedir=/var/lib/locate ;;
        gawk)
            sed -i 's/extras//' Makefile.in
            configure_target ./build-aux/config.guess
            ;;
        gzip) ./configure --prefix=/usr --host="$LFS_TGT" ;;
        xz) configure_target ./build-aux/config.guess --disable-static --docdir="/usr/share/doc/$source" ;;
        binutils-pass2)
            sed -i '6031s/$add_dir//' ltmain.sh
            mkdir build && cd build
            ../configure --prefix=/usr --build="$(../config.guess)" --host="$LFS_TGT" \
                --disable-nls --enable-shared --enable-gprofng=no --disable-werror --enable-64-bit-bfd \
                --enable-new-dtags --enable-default-hash-style=gnu
            ;;
        gcc-pass2)
            local dependency package
            for dependency in "$@"; do
                tar -xf "$sources/$dependency"
                package=${dependency%.tar.*}
                mv -- "$package" "${package%%-*}"
            done
            sed -i '/m64=/s/lib64/lib/' gcc/config/i386/t-linux64
            sed -i '/thread_header =/s/@.*@/gthr-posix.h/' libgcc/Makefile.in libstdc++-v3/include/Makefile.in
            mkdir build && cd build
            ../configure --build="$(../config.guess)" --host="$LFS_TGT" --target="$LFS_TGT" \
                --prefix=/usr --with-build-sysroot="$LFS" --enable-default-pie --enable-default-ssp \
                --disable-nls --disable-multilib --disable-libatomic --disable-libgomp --disable-libquadmath \
                --disable-libsanitizer --disable-libssp --disable-libvtv --enable-languages=c,c++ \
                LDFLAGS_FOR_TARGET="-L$PWD/$LFS_TGT/libgcc"
            ;;
        *) printf 'Bilinmeyen aşama: %s\n' "$stage" >&2; return 1 ;;
    esac

    make "${build_options[@]}"
    make "${build_options[@]}" DESTDIR="$LFS" install

    case $stage in
        ncurses)
            ln -sfn libncursesw.so "$LFS/usr/lib/libncurses.so"
            sed -i 's/^#if.*XOPEN.*$/#if 1/' "$LFS/usr/include/curses.h"
            ;;
        bash) ln -sfn bash "$LFS/usr/bin/sh" ;;
        coreutils)
            mv -- "$LFS/usr/bin/chroot" "$LFS/usr/sbin/"
            mkdir -p "$LFS/usr/share/man/man8"
            mv -- "$LFS/usr/share/man/man1/chroot.1" "$LFS/usr/share/man/man8/chroot.8"
            sed -i 's/"1"/"8"/' "$LFS/usr/share/man/man8/chroot.8"
            ;;
        file) rm -f -- "$LFS/usr/lib/libmagic.la" ;;
        xz) rm -f -- "$LFS/usr/lib/liblzma.la" ;;
        binutils-pass2) rm -f -- "$LFS/usr/lib/"lib{bfd,ctf,ctf-nobfd,opcodes,sframe}.{a,la} ;;
        gcc-pass2) ln -sfn gcc "$LFS/usr/bin/cc" ;;
    esac
}

verify_stage() {
    local executable=$LFS/usr/bin/$1 dependencies
    dependencies=$("$loader" --inhibit-cache --library-path "$LFS/usr/lib" --list "$executable")
    awk -v sysroot="$LFS/" '$2 == "=>" && index($3, sysroot) != 1 { exit 1 }' <<< "$dependencies"
    local version_option=--version
    if [[ $1 == tput ]]; then version_option=-V; fi
    "$loader" --inhibit-cache --library-path "$LFS/usr/lib" "$executable" "$version_option"
}

while read -r stage archive executable dependencies; do
    [[ -n $stage ]] || continue
    if [[ ! -f $state/$stage.done ]]; then
        work=$(mktemp -d -- "$state/$stage.XXXXXXXX")
        read -r -a packages <<< "$dependencies"
        printf 'Derleniyor: %s (günlük: %s/%s.log)\n' "$stage" "$state" "$stage"
        (
            cd -- "$work"
            build_stage "$stage" "$archive" "${packages[@]}"
            verify_stage "$executable"
        ) < /dev/null > "$state/$stage.log" 2>&1
        date -u +%FT%TZ > "$state/$stage.done"
        rm -rf -- "$work"
    else
        verify_stage "$executable" > "$state/$stage.verify.log" 2>&1
    fi
    printf '[TAMAM] %s\n' "$stage"
done < "$plan"
