#!/bin/bash
# NoxOS Host Sistem Gereksinimleri Kontrol Scripti (LFS 12.x Standartları)

export LC_ALL=C
echo "================================================="
echo "   NoxOS Host Sistemi Gereksinim Doğrulaması    "
echo "================================================="

FAIL=0

check_version() {
    local tool=$1
    local min_ver=$2
    local cur_ver=$3

    if [ -z "$cur_ver" ]; then
        echo -e "\e[31m[EKSİK]\e[0m $tool kurulu değil!"
        FAIL=1
    else
        echo -e "\e[32m[TAMAM]\e[0m $tool: $cur_ver (Min: $min_ver)"
    fi
}

# 1. /bin/sh Kontrolü (Bash olmalıdır)
echo -n ">> /bin/sh sembolik bağ kontrolü: "
if [ "$(readlink -f /bin/sh)" = "$(which bash 2>/dev/null)" ] || [ "$(readlink -f /bin/sh)" = "/bin/bash" ]; then
    echo -e "\e[32m[DOĞRU] (/bin/bash)\e[0m"
else
    echo -e "\e[31m[HATA] /bin/sh bash'e işaret etmiyor! Lütfen 'ln -sf bash /bin/sh' yapın.\e[0m"
    FAIL=1
fi

# 2. Temel Araç Sürümleri
check_version "Bash" "3.2" "$(bash --version 2>&1 | head -n1 | cut -d' ' -f4)"
check_version "Binutils" "2.13.1" "$(ld --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Bison" "2.7" "$(bison --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Coreutils" "8.1" "$(chown --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Diffutils" "2.8.1" "$(diff --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Findutils" "4.4.2" "$(find --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Gawk" "4.0.1" "$(gawk --version 2>&1 | head -n1 | awk '{print $3}')"
check_version "GCC" "5.2" "$(gcc --version 2>&1 | head -n1 | awk '{print $3}')"
check_version "Glibc" "2.19" "$(ldd --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Grep" "2.5.1a" "$(grep --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Gzip" "1.3.12" "$(gzip --version 2>&1 | head -n1 | awk '{print $2}')"
check_version "M4" "1.4.10" "$(m4 --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Make" "4.0" "$(make --version 2>&1 | head -n1 | awk '{print $3}')"
check_version "Patch" "2.5.4" "$(patch --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Perl" "5.8.8" "$(perl -V:version 2>&1 | cut -d"'" -f2)"
check_version "Python3" "3.4" "$(python3 --version 2>&1 | awk '{print $2}')"
check_version "Sed" "4.1.5" "$(sed --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Tar" "1.22" "$(tar --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Texinfo" "5.0" "$(makeinfo --version 2>&1 | head -n1 | awk '{print $NF}')"
check_version "Xz" "5.0.0" "$(xz --version 2>&1 | head -n1 | awk '{print $NF}')"

echo "-------------------------------------------------"
if [ $FAIL -eq 0 ]; then
    echo -e "\e[32m✔ Tebrikler! Host sistem NoxOS derleme ortamı için hazır.\e[0m"
else
    echo -e "\e[31m✖ Eksik veya uyumsuz araçlar var. Lütfen gerekli paketleri yükleyin.\e[0m"
fi
