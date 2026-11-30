#!/bin/bash

export LC_ALL=C
FAIL=0
TOOL_VERSION=

check_version() {
    local tool=$1 min_ver=$2 command_name=$3
    shift 3
    local output first_line cur_ver oldest

    TOOL_VERSION=
    if ! command -v "$command_name" >/dev/null 2>&1; then
        printf '[EKSİK] %s: %s bulunamadı.\n' "$tool" "$command_name"
        FAIL=1
        return 1
    fi

    if ! output=$("$command_name" "$@" 2>&1); then
        printf '[HATA] %s sürümü okunamadı.\n' "$tool"
        FAIL=1
        return 1
    fi

    read -r first_line <<< "$output"
    if [[ $first_line =~ ([0-9]+([.][0-9]+)+[a-z]?) ]]; then
        cur_ver=${BASH_REMATCH[1]}
    else
        printf '[HATA] %s çıktısında geçerli sürüm bulunamadı.\n' "$tool"
        FAIL=1
        return 1
    fi

    if ! output=$(printf '%s\n%s\n' "$min_ver" "$cur_ver" | sort -V); then
        printf '[HATA] %s sürümü karşılaştırılamadı.\n' "$tool"
        FAIL=1
        return 1
    fi
    read -r oldest <<< "$output"
    if [[ $oldest != "$min_ver" ]]; then
        printf '[UYUMSUZ] %s: %s (minimum: %s).\n' "$tool" "$cur_ver" "$min_ver"
        FAIL=1
        return 1
    fi

    printf '[TAMAM] %s: %s (minimum: %s).\n' "$tool" "$cur_ver" "$min_ver"
    TOOL_VERSION=$cur_ver
}

warn_newer_version() {
    local tool=$1 tested_max=$2 require_tested=$3
    local versions
    versions=$(printf '%s\n%s\n' "$TOOL_VERSION" "$tested_max" | sort -V) || return
    if [[ ${versions%%$'\n'*} != "$TOOL_VERSION" ]]; then
        printf '[UYARI] %s %s, LFS 12.4 ile test edilen üst sürümü (%s) aşıyor.\n' \
            "$tool" "$TOOL_VERSION" "$tested_max"
        if [[ $require_tested == yes ]]; then FAIL=1; fi
    fi
}

check_tool_identity() {
    local executable=$1 expected=$2 output
    if output=$("$executable" --version 2>&1) && [[ $output == *"$expected"* ]]; then
        printf '[TAMAM] %s: %s.\n' "$executable" "$expected"
    else
        printf '[HATA] %s için %s gerekli.\n' "$executable" "$expected"
        FAIL=1
    fi
}

check_cpp_compiler() (
    local test_dir
    test_dir=$(mktemp -d) || return 1
    trap 'rm -rf -- "$test_dir"' EXIT

    printf '#include <iostream>\nint main() { std::cout << "noxos"; }\n' |
        g++ -x c++ -o "$test_dir/probe" - && [[ $("$test_dir/probe") == noxos ]]
)

check_runtime() {
    check_tool_identity /usr/bin/awk 'GNU Awk'
    check_tool_identity /usr/bin/yacc 'GNU Bison'

    if python3 -c 'import os, pty; master, slave = pty.openpty(); os.close(master); os.close(slave)'; then
        printf '[TAMAM] UNIX 98 PTY açılabiliyor.\n'
    else
        printf '[HATA] UNIX 98 PTY açılamadı.\n'
        FAIL=1
    fi

    if check_cpp_compiler; then
        printf '[TAMAM] C++ programı derlendi ve çalıştırıldı.\n'
    else
        printf '[HATA] C++ programı derlenemedi veya çalıştırılamadı.\n'
        FAIL=1
    fi

    local cores
    if cores=$(nproc) && [[ $cores =~ ^[1-9][0-9]*$ ]]; then
        printf '[TAMAM] Kullanılabilir mantıksal işlemci: %s.\n' "$cores"
    else
        printf '[HATA] Kullanılabilir işlemci sayısı okunamadı.\n'
        FAIL=1
    fi
}

main() {
    FAIL=0
    local require_tested_toolchain=no
    if [[ ${1:-} == --require-tested-toolchain ]]; then
        require_tested_toolchain=yes
        shift
    fi
    if [[ $# != 0 ]]; then
        printf 'Kullanım: 00-check-host.sh [--require-tested-toolchain]\n' >&2
        return 1
    fi
    printf 'NoxOS host araç doğrulaması (LFS 12.4-systemd)\n'

    if ! command -v uname >/dev/null 2>&1 || [[ $(uname -s) != Linux ]]; then
        printf '[HATA] Derleme için Linux gereklidir; Git Bash bir LFS derleme ortamı değildir.\n'
        return 1
    fi
    if ! command -v sort >/dev/null 2>&1 || ! printf '1\n' | sort -V >/dev/null 2>&1; then
        printf '[HATA] Sürüm karşılaştırması için GNU sort -V gereklidir.\n'
        return 1
    fi

    local sh_path bash_path
    sh_path=$(readlink -f /bin/sh 2>/dev/null)
    bash_path=$(command -v bash)
    bash_path=$(readlink -f "$bash_path" 2>/dev/null)
    if [[ -n $sh_path && -n $bash_path && $sh_path -ef $bash_path ]]; then
        printf '[TAMAM] /bin/sh Bash kullanıyor.\n'
    else
        printf '[HATA] /bin/sh Bash kullanmıyor; izole Linux derleme ortamını yapılandırın.\n'
        FAIL=1
    fi

    check_tool_identity sort 'GNU coreutils'
    check_version Coreutils 8.1 sort --version
    check_version Bash 3.2 bash --version
    if check_version Binutils 2.13.1 ld --version; then
        warn_newer_version Binutils 2.45 "$require_tested_toolchain"
    fi
    check_version Bison 2.7 bison --version
    check_version Diffutils 2.8.1 diff --version
    check_version Findutils 4.2.31 find --version
    check_version Gawk 4.0.1 gawk --version
    if check_version GCC 5.4 gcc --version; then
        warn_newer_version GCC 15.2.0 "$require_tested_toolchain"
    fi
    if check_version 'GCC (C++)' 5.4 g++ --version; then
        warn_newer_version 'GCC (C++)' 15.2.0 "$require_tested_toolchain"
    fi
    check_version Glibc 2.19 ldd --version
    check_version Grep 2.5.1a grep --version
    check_version Gzip 1.3.12 gzip --version
    check_version M4 1.4.10 m4 --version
    check_version Make 4.0 make --version
    check_version Patch 2.5.4 patch --version
    check_version Perl 5.8.8 perl -V:version
    check_version Python3 3.4 python3 --version
    check_version Sed 4.1.5 sed --version
    check_version Tar 1.22 tar --version
    check_version Texinfo 5.0 makeinfo --version
    check_version Xz 5.0.0 xz --version
    check_version 'Linux çekirdeği' 5.4 uname -r
    check_runtime

    if [[ $FAIL -ne 0 ]]; then
        printf '[HATA] Host doğrulaması başarısız.\n'
        return 1
    fi

    printf '[TAMAM] LFS 12.4-systemd host kontrolleri geçti.\n'
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
    main "$@"
fi
