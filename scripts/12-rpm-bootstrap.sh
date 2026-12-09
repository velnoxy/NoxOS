#!/bin/bash
# Faz 6, F6-06: derleme kökündeki temel sistemi RPM veritabanına kaydeder.
#
# 1. packaging/rpm/generate_bootstrap_specs.py tüm aşama kayıtlarından (.final-system, .phase5,
#    .phase6) paket başına spec ve dosya listesi üretir.
# 2. Chroot içinde her spec, dosyaları kurulu kökten kopyalayarak paketlenir.
# 3. Paketler `rpm -i --justdb` ile yalnızca veritabanına yazılır; dosyalara dokunulmaz.
#
# Sonuç: `rpm -qf`, `rpm -V`, `dnf5` kurulu sistemi tanır ve depodan gelen paketlerin
# bağımlılıkları (ör. libc.so.6()(64bit)) kurulu paketlerden karşılanır.
set -euo pipefail
export LC_ALL=C

die() { printf '[HATA] %s\n' "$*" >&2; exit 1; }

[[ $EUID == 0 && $# == 1 && $1 == /* ]] || die 'Kullanım: 12-rpm-bootstrap.sh /derleme-kökü'
root=$(realpath -e -- "$1")
[[ $root != / && -f $root/.noxos-build-root && -f $root/sources/.phase6/verified ]] ||
    die 'Faz 6 tamamlanmış derleme kökü gerekli.'
scripts=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
repo=$scripts/..
work=$root/sources/.rpm-bootstrap

# Yeniden çalıştırılabilir: her çalıştırma kaydı güncel dosya listeleriyle yeniler
# (`rpm -U --justdb --replacepkgs`). Önceki çalıştırmanın paketleri silinir.
mkdir -p -- "$work"
rm -rf -- "$work"/specs.*
specs=$(mktemp -d -- "$work/specs.XXXXXXXX")
python3 -B "$repo/packaging/rpm/generate_bootstrap_specs.py" \
    --root "$root" --output-dir "$specs" \
    --manifest "$repo/sources/noxos-blfs-manifest.json" \
    --lfs-order "$repo/sources/lfs-12.4-systemd/final-system-order.txt"

inner=/sources/.rpm-bootstrap/${specs##*/}
cat > "$specs/run.sh" <<EOF
#!/bin/bash
set -euo pipefail
w=$inner
top=\$w/rpmbuild
mkdir -p "\$top" "\$w/logs"
for spec in "\$w"/*.spec; do
    name=\${spec##*/}
    name=\${name%.spec}
    if ! rpmbuild -bb --define "_topdir \$top" --define "noxos_rootfs /" \\
        --define "noxos_listdir \$w" "\$spec" > "\$w/logs/\$name.log" 2>&1; then
        printf '[HATA] %s paketlenemedi:\n' "\$name" >&2
        tail -n 25 "\$w/logs/\$name.log" >&2
        exit 1
    fi
done
[[ -d /var/lib/rpm ]] || rpm --initdb
# unshare eklentisi chroot içinde (/ bağlama noktası değil) mount yayılımını değiştiremez; --justdb ile gerekmez.
rpm -U --justdb --nodeps --noscripts --notriggers --noplugins --replacepkgs --oldpackage "\$top"/RPMS/*/*.rpm
printf 'Kayıtlı paket sayısı: %s\n' "\$(rpm -qa | wc -l)"
rpm -qf /usr/bin/bash /usr/lib/libc.so.6 /usr/bin/dnf5
rpm -q --whatprovides 'libc.so.6()(64bit)'
EOF
chmod 0755 "$specs/run.sh"
bash "$scripts/04-enter-chroot.sh" "$root" /bin/bash "$inner/run.sh"
printf '%s\n' "${specs##*/}" > "$work/done"
printf 'RPM veritabanı kaydı tamamlandı: %s\n' "$work/done"
