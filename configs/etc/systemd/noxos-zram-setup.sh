#!/bin/sh
# NoxOS Zstd ZRAM takas kurulum yardımcısı (zram-generator yoksa devreye girer).

set -eu

action=${1:-start}
if [ "$action" = "stop" ]; then
    if command -v swapoff >/dev/null 2>&1; then
        swapoff /dev/zram0 2>/dev/null || true
    fi
    if command -v zramctl >/dev/null 2>&1; then
        zramctl -r /dev/zram0 2>/dev/null || true
    fi
    exit 0
fi

[ -e /sys/class/zram-control ] || [ -b /dev/zram0 ] || exit 0
command -v zramctl >/dev/null 2>&1 || exit 0
command -v mkswap >/dev/null 2>&1 || exit 0
command -v swapon >/dev/null 2>&1 || exit 0

size_k=$(awk '/^MemTotal:/ {m=int($2/2); if (m>8388608) m=8388608; if (m<65536) m=65536; printf "%dK", m}' /proc/meminfo)
dev=$(zramctl -f -a zstd -s "$size_k")
mkswap "$dev" >/dev/null
swapon -p 100 "$dev"
