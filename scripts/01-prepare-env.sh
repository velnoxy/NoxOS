#!/bin/bash
# NoxOS Derleme Ortamı ve Değişkenleri Hazırlık Scripti

export NOXOS=/mnt/noxos
export NOXOS_TGT=x86_64-noxos-linux-gnu
export LC_ALL=POSIX
export PATH=$NOXOS/tools/bin:/bin:/usr/bin
export MAKEFLAGS="-j$(nproc 2>/dev/null || echo 4)"

echo ">> NoxOS Çevre Değişkenleri Yüklendi:"
echo "   NOXOS     : $NOXOS"
echo "   NOXOS_TGT : $NOXOS_TGT"
echo "   MAKEFLAGS : $MAKEFLAGS"
echo "   PATH      : $PATH"

if [ "$EUID" -eq 0 ]; then
    echo ">> Dizinler hazırlanıyor..."
    mkdir -pv $NOXOS/{sources,tools,boot,etc,bin,lib,sbin,usr,var}
    chmod -v a+wt $NOXOS/sources
    echo ">> $NOXOS dizin ağacı hazır."
else
    echo "[Bilgi] Kök dizin izinleri için bu scripti sudo ile de çalıştırabilirsiniz."
fi
