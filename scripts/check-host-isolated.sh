#!/bin/bash
set -euo pipefail
export PATH=/usr/sbin:/usr/bin:/sbin:/bin

build_user=${SUDO_USER:-}
if [[ $# -gt 0 && $1 != --* ]]; then build_user=$1; shift; fi
if [[ $EUID != 0 || -z $build_user ]] || ! build_uid=$(id -u -- "$build_user") || [[ $build_uid == 0 ]]; then
    printf 'Kullanım: sudo bash scripts/check-host-isolated.sh [derleme-kullanıcısı] [--require-tested-toolchain]\n' >&2
    exit 1
fi
if [[ $(readlink -f /bin) != /usr/bin ]]; then
    printf 'Bu yalıtım betiği /bin ve /usr/bin dizinleri birleşik olan Linux ortamları içindir.\n' >&2
    exit 1
fi

script_dir=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")
mount_dir=$(mktemp -d /tmp/noxos-host.XXXXXXXX)
trap 'rmdir -- "$mount_dir"' EXIT

unshare --mount --propagation private -- bash -euc '
    mount -t tmpfs -o mode=0700,nosuid,nodev tmpfs "$3"
    mkdir "$3/upper" "$3/work"
    mount -t overlay overlay \
        -o "lowerdir=/usr/bin,upperdir=$3/upper,workdir=$3/work" \
        /usr/bin
    ln -sfn bash /usr/bin/sh
    user=$1 script=$2/00-check-host.sh
    shift 3
    exec runuser -u "$user" -- /bin/bash "$script" "$@"
' noxos-host-check "$build_user" "$script_dir" "$mount_dir" "$@"
