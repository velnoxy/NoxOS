#!/bin/sh
# noxos-zapret: Zapret2 preset yönetimi (liste, seçim, kapatma, durum).
#
#   noxos-zapret list          preset listesi (etkin olan işaretli)
#   noxos-zapret set ID        preseti etkinleştirir ve servisi yeniden başlatır
#   noxos-zapret off           Zapret2'yi kapatır
#   noxos-zapret status        seçili preset ve servis durumu
#
# Asıl iş /usr/libexec/noxos-zapret2-preset aracındadır (yapılandırmayı yazar); bu betik yalnızca kullanıcı arayüzü ve
# systemd çağrısıdır. Yazma işlemleri için kök yetkisi gerekir: kök değilse sudo kullanılır.

set -eu

CONF=/etc/zapret2/noxos.conf
PRESETS=/etc/zapret2/presets.json
TOOL=/usr/libexec/noxos-zapret2-preset

usage() {
    sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'
    exit "${1:-0}"
}

as_root() {
    if [ "$(id -u)" = 0 ]; then "$@"; else sudo "$@"; fi
}

current() {
    ZAPRET2_PRESET=none
    # shellcheck source=/dev/null
    [ -f "$CONF" ] && . "$CONF"
    printf '%s' "${ZAPRET2_PRESET:-none}"
}

cmd_list() {
    cur=$(current)
    python3 - "$PRESETS" "$cur" <<'PY'
import json, sys
presets, cur = sys.argv[1], sys.argv[2]
for p in json.load(open(presets, encoding="utf-8")):
    mark = "*" if p["id"] == cur else " "
    print(f"{mark} {p['id']:<20} {p['label']}")
print(f"{'*' if cur == 'none' else ' '} {'none':<20} Devre Dışı")
PY
}

cmd_set() {
    [ $# = 1 ] || usage 1
    as_root python3 -B "$TOOL" --root / --preset "$1"
    if [ "$1" = none ]; then
        as_root systemctl disable --now zapret2.service
    else
        as_root systemctl enable zapret2.service
        as_root systemctl restart zapret2.service
    fi
}

cmd_status() {
    printf 'Preset: %s\n' "$(current)"
    systemctl is-active zapret2.service 2>/dev/null || true
}

case "${1:-}" in
    list) cmd_list ;;
    set) shift; cmd_set "$@" ;;
    off) cmd_set none ;;
    status) cmd_status ;;
    -h | --help | help | "") usage 0 ;;
    *) usage 1 ;;
esac
