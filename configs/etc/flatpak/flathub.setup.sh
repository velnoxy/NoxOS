#!/bin/sh
# NoxOS Flatpak & Flathub Entegrasyon Scripti
# Kullanıcıların Steam, Discord, Spotify gibi 32-bit ve tescilli yazılımlara anında erişmesini sağlar.

echo ">> NoxOS Flatpak & Flathub deposu yapılandırılıyor..."
if command -v flatpak >/dev/null 2>&1; then
    flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    echo ">> Flathub deposu başarıyla aktif edildi."
else
    echo "!! Uyarı: flatpak ikili dosyası sistemde bulunamadı."
fi
