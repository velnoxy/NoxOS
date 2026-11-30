#!/bin/sh

scope=${1:---system}
case $scope in
    --user|--system) ;;
    *) printf 'Kullanım: %s [--system | --user]\n' "$0" >&2; exit 2 ;;
esac
if [ "$#" -gt 1 ]; then
    printf 'Yalnızca bir kurulum kapsamı seçin.\n' >&2
    exit 2
fi

if ! command -v flatpak >/dev/null 2>&1; then
    printf 'Flatpak kurulu değil.\n' >&2
    exit 127
fi

if flatpak remote-add "$scope" --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo; then
    printf 'Flathub deposu hazır (%s).\n' "$scope"
else
    result=$?
    printf 'Flathub deposu yapılandırılamadı (%s).\n' "$scope" >&2
    exit "$result"
fi
