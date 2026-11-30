#!/bin/sh
# NoxOS Zapret2 systemd başlatma sarmalayıcısı.

set -eu

CONF="${NOXOS_ZAPRET2_CONF:-/etc/zapret2/noxos.conf}"
[ -f "$CONF" ] || exit 0
# shellcheck source=/dev/null
. "$CONF"

[ "${ZAPRET2_ENABLED:-0}" = "1" ] || exit 0
[ -n "${ZAPRET2_ARGS:-}" ] || exit 0

NFQWS_BIN=$(command -v nfqws2 || command -v nfqws || true)
[ -n "$NFQWS_BIN" ] || {
    printf '[HATA] nfqws2 ikili dosyası bulunamadı.\n' >&2
    exit 127
}
command -v nft >/dev/null 2>&1 || {
    printf '[HATA] nft komutu bulunamadı.\n' >&2
    exit 127
}

QNUM="${ZAPRET2_QNUM:-200}"
cleanup() {
    nft delete table inet noxos_zapret2 2>/dev/null || true
}
trap cleanup EXIT INT TERM

cleanup
nft -f - <<EOF
table inet noxos_zapret2 {
    chain postrouting {
        type filter hook postrouting priority mangle; policy accept;
        tcp dport { 80, 443 } ct original packets 1-12 queue num $QNUM bypass
    }
}
EOF

# Seçilen preset parametreleriyle nfqws2 başlatılır (satır içi kelime ayrıştırma kasıtlı).
# shellcheck disable=SC2086
exec "$NFQWS_BIN" --qnum="$QNUM" $ZAPRET2_ARGS
