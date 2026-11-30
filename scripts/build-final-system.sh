#!/bin/bash
set -euo pipefail
set +h

[[ $EUID == 0 && -f /.noxos-build-root && -f /sources/.chroot-tools/verified && -c /dev/null ]] || {
    printf '[HATA] Önce NoxOS chroot geçici araçları doğrulanmalı.\n' >&2
    exit 1
}

recipes=/sources/.final-recipes
state=/sources/.final-system
mkdir -p -- "$state"
(cd -- "$recipes" && sha256sum --check --strict --quiet SHA256SUMS)

if [[ ! -f $state/initialized ]]; then
    build_uid=$(</.noxos-build-root)
    [[ $build_uid =~ ^[1-9][0-9]*$ ]]
    chown -hR --from="$build_uid" root:root /usr /etc /var /tools /lib64

    for file in passwd group; do
        while IFS= read -r entry; do
            name=${entry%%:*}
            if ! grep -q "^$name:" "/etc/$file"; then
                printf '%s\n' "$entry" >> "/etc/$file"
            fi
        done < "$recipes/$file"
    done
    [[ $(id -u tester) == 101 && $(id -g tester) == 101 ]]
    install -d -o tester -g tester -m 0755 /home/tester
    touch /var/log/{btmp,lastlog,faillog,wtmp}
    chgrp utmp /var/log/lastlog
    chmod 0664 /var/log/lastlog
    chmod 0600 /var/log/btmp
    date -u +%FT%TZ > "$state/initialized"
fi

while read -r stage _; do
    recipe=$recipes/$stage.sh
    digest=$(sha256sum < "$recipe")
    digest=${digest%% *}
    if [[ -f $state/$stage.done ]]; then
        [[ $(<"$state/$stage.done") == "$digest" ]] || {
            printf '[HATA] Tamamlanan tarif değişmiş: %s\n' "$stage" >&2
            exit 1
        }
        printf '[TAMAM] %s daha önce kuruldu.\n' "$stage"
        continue
    fi
    export TEST_LOG=$state/$stage.test.log
    : > "$TEST_LOG"
    printf 'Derleniyor: %s (günlük: %s/%s.log)\n' "$stage" "$state" "$stage"
    touch "$state/$stage.started"
    bash "$recipe" < /dev/null > "$state/$stage.log" 2>&1
    find /etc /usr /var /lib64 -xdev ! -type d -cnewer "$state/$stage.started" -print |
        sort > "$state/$stage.files"
    printf '%s\n' "$digest" > "$state/$stage.done"
    printf '[TAMAM] %s\n' "$stage"
done < "$recipes/order.txt"

test -x /usr/lib/systemd/systemd
test -x /usr/bin/gcc
printf '#include <stdio.h>\nint main(void) { puts("NoxOS"); }\n' > "$state/probe.c"
/usr/bin/gcc "$state/probe.c" -o "$state/probe"
[[ $("$state/probe") == NoxOS ]]
/usr/lib/systemd/systemd --version
date -u +%FT%TZ > "$state/verified"
printf 'Temel sistem paketleri ve yerel derleme doğrulandı. Paket test günlükleri ayrı değerlendirilir.\n'
