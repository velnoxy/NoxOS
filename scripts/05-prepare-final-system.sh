#!/bin/bash
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $# == 3 || ( $# == 5 && $4 == --testsuite && ( $5 == 0 || $5 == 1 ) ) ]] ||
    die 'Kullanım: 05-prepare-final-system.sh LFS_KİTABI JHALFS ÇIKTI_DİZİNİ [--testsuite 0|1]'
book=$(realpath -e -- "$1")
jhalfs=$(realpath -e -- "$2")
output=$(realpath -m -- "$3")
testsuite=${5:-1}
scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
order=$scripts/../sources/lfs-12.4-systemd/final-system-order.txt

book_revision=f0b3f9227374d70a90af83fc9a885bdef20e4123
jhalfs_revision=a13fd9828b8c28d02dfde824a441cd7dd3a1643d
[[ ! -e $output ]] || die 'Tarif çıktısı için yeni bir dizin seçin.'
[[ $(git -C "$book" rev-parse HEAD) == "$book_revision" ]] || die 'LFS r12.4 revizyonu uyuşmuyor.'
[[ $(git -C "$jhalfs" rev-parse HEAD) == "$jhalfs_revision" ]] || die 'jhalfs revizyonu uyuşmuyor.'
[[ -z $(git -C "$book" status --porcelain) && -z $(git -C "$jhalfs" status --porcelain) ]] ||
    die 'LFS ve jhalfs kaynakları değişiklik içermemeli.'

parent=$(dirname -- "$output")
mkdir -p -- "$parent"
work=$(mktemp -d -- "$parent/.noxos-recipes.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

git clone --quiet --shared "$book" "$work/book"
git -C "$work/book" checkout --quiet --detach "$book_revision"
(cd "$work/book" && bash process-scripts.sh && bash git-version.sh systemd)
xsltproc --nonet --xinclude --stringparam profile.revision systemd --stringparam profile.arch default \
    --output "$work/book.xml" "$work/book/stylesheets/lfs-xsl/profile.xsl" "$work/book/index.xml"
xsltproc --nonet --stringparam testsuite "$testsuite" --stringparam jobs '$(nproc)' \
    --stringparam luser-lgroup noxos:noxos --stringparam page A4 \
    --stringparam timezone Europe/Istanbul --stringparam lang tr_TR.UTF-8 \
    --output "$work/generated/" "$jhalfs/LFS/lfs.xsl" "$work/book.xml"

bundle=$work/bundle
mkdir -p -- "$bundle"
shopt -s nullglob
while read -r stage archive _; do
    matches=()
    for recipe in "$work/generated/chapter08/"*-*; do
        slug=${recipe##*/}
        slug=${slug#*-}
        if [[ ${slug,,} == "$stage" ]]; then matches+=("$recipe"); fi
    done
    [[ ${#matches[@]} == 1 ]] || die "Bölüm 8 tarifi benzersiz değil: $stage"
    [[ $(sed -n 's/^PACKAGE=//p' "${matches[0]}") == "$archive" ]] || die "Tarif arşivi uyuşmuyor: $stage"
    bash -n "${matches[0]}"
    install -m 0644 "${matches[0]}" "$bundle/$stage.sh"
    if [[ $stage == gmp ]]; then
        # GMP varsayılan olarak derleme makinesinin işlemcisine (ör. BMI2/ADX) göre derlenir;
        # başka işlemcilerde ve QEMU taban işlemcisinde SIGILL verir. Jenerik x86-64 derle.
        sed -i 's|--enable-cxx|--enable-cxx --host=none-linux-gnu|' "$bundle/$stage.sh"
        grep -q -- '--host=none-linux-gnu' "$bundle/$stage.sh" || die 'GMP jenerik derleme bayrağı eklenemedi.'
        bash -n "$bundle/$stage.sh"
    fi
    if [[ $stage == libffi ]]; then
        # LFS tarifi --with-gcc-arch=native kullanır; çıktı derleme makinesinin AVX gibi komutlarını
        # içerir ve taban işlemcilerde (QEMU qemu64 dahil) SIGILL verir. Jenerik x86-64 derle.
        sed -i 's|--with-gcc-arch=native|--with-gcc-arch=x86-64|' "$bundle/$stage.sh"
        grep -q -- '--with-gcc-arch=x86-64' "$bundle/$stage.sh" || die 'libffi jenerik derleme bayrağı eklenemedi.'
        bash -n "$bundle/$stage.sh"
    fi
done < "$order"

install -m 0644 "$order" "$bundle/order.txt"
for file in passwd group; do
    account_data="//sect1[@id='ch-tools-createfiles']//userinput[starts-with(normalize-space(.), 'cat > /etc/$file <<')]/literal"
    xmllint --nonet --xpath "string($account_data)" "$work/book.xml" | sed '/^$/d' > "$bundle/$file"
    grep -q '^root:x:0:' "$bundle/$file" || die "Bölüm 7 hesap kayıtları bulunamadı: $file"
done
printf '%s\n' 'tester:x:101:101::/home/tester:/bin/bash' >> "$bundle/passwd"
printf '%s\n' 'tester:x:101:' >> "$bundle/group"
printf 'LFS %s\njhalfs %s\n' "$book_revision" "$jhalfs_revision" > "$bundle/revisions.txt"
(cd "$bundle" && sha256sum order.txt revisions.txt passwd group ./*.sh > SHA256SUMS)
mv -T -- "$bundle" "$output"
printf 'Bölüm 8 tarifleri hazır: %s\n' "$output"
