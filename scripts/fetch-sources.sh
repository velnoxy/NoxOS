#!/bin/bash
# LFS kaynak arşivlerini wget-list'ten indirir: kısa zaman aşımı, yeniden deneme ve
# ftp.gnu.org için yedek aynalar. Doğrulama ayrıca verify-sources.py ile yapılır.
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $# == 2 ]] || die 'Kullanım: fetch-sources.sh WGET_LİSTESİ HEDEF_DİZİN'
list=$(realpath -e -- "$1")
dest=$(realpath -m -- "$2")
mkdir -p -- "$dest"

timeout_s=${NOXOS_FETCH_TIMEOUT:-20}
failed=()

fetch() {
    local url=$1 target=$2
    wget --quiet --timeout="$timeout_s" --tries=2 --waitretry=3 --output-document="$target.part" -- "$url"
}

while IFS= read -r url; do
    [[ -n $url ]] || continue
    name=${url##*/}
    [[ $name =~ ^[A-Za-z0-9][A-Za-z0-9_.+-]*$ ]] || die "Geçersiz dosya adı: $name"
    if [[ -s $dest/$name ]]; then continue; fi

    candidates=("$url")
    if [[ $url == https://ftp.gnu.org/gnu/* ]]; then
        path=${url#https://ftp.gnu.org/gnu/}
        candidates+=("https://ftpmirror.gnu.org/gnu/$path" "https://mirrors.kernel.org/gnu/$path")
    fi

    ok=0
    for candidate in "${candidates[@]}"; do
        if fetch "$candidate" "$dest/$name"; then
            mv -f -- "$dest/$name.part" "$dest/$name"
            printf 'indirildi: %s\n' "$name"
            ok=1
            break
        fi
        printf '[UYARI] %s indirilemedi: %s\n' "$name" "$candidate" >&2
    done
    [[ $ok == 1 ]] || failed+=("$name")
done < "$list"

if (( ${#failed[@]} > 0 )); then
    printf '[HATA] İndirilemeyen kaynaklar: %s\n' "${failed[*]}" >&2
    exit 1
fi
printf 'Tüm kaynaklar hazır: %s\n' "$dest"
