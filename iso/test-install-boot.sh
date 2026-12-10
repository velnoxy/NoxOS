#!/bin/bash
# Kurulum öz-sınaması: test ISO'sunu (NOXOS_INSTALL_TEST=1 ile üretilmiş) boş bir NVMe diskle açar, kurulumu bekler,
# sonra yalnızca diskten (ISO'suz) UEFI ile açıp oturum açma istemine ulaşıldığını doğrular.
# Kullanım: test-install-boot.sh ISO ÇIKTI_DİZİNİ
set -euo pipefail
export LC_ALL=C
[[ $# == 2 ]] || { echo 'Kullanım: test-install-boot.sh ISO ÇIKTI_DİZİNİ' >&2; exit 1; }
iso=$(realpath -e -- "$1"); out=$(realpath -m -- "$2"); mkdir -p "$out"
accel=tcg; [[ -w /dev/kvm ]] && accel=kvm
cpu=qemu64; [[ $accel == kvm ]] && cpu=host
disk=$out/disk.raw; rm -f "$disk"; truncate -s 24G "$disk"
vars=$out/vars.fd
cp -- "${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}" "$vars"
fw=(-drive "if=pflash,unit=0,format=raw,readonly=on,file=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}" -drive "if=pflash,unit=1,format=raw,file=$vars")
common=(-machine "q35,accel=$accel" -cpu "$cpu" -smp 4 -m 4096 -display none -nic user,model=virtio-net-pci -no-reboot
        -drive "file=$disk,format=raw,if=none,id=nvm" -device nvme,drive=nvm,serial=noxtest)
: > "$out/install.ttyS0"; : > "$out/install.ttyS1"
timeout 900 qemu-system-x86_64 "${common[@]}" "${fw[@]}" -boot d -cdrom "$iso" \
    -serial "file:$out/install.ttyS0" -serial "file:$out/install.ttyS1" || true
grep -q INSTALL_SELFTEST_DONE "$out/install.ttyS1" || { echo "KURULUM_BASARISIZ"; tail -25 "$out/install.ttyS1"; exit 1; }
echo "KURULUM_TAMAM"
: > "$out/boot.ttyS0"
timeout 300 qemu-system-x86_64 "${common[@]}" "${fw[@]}" -serial "file:$out/boot.ttyS0" || true
if grep -aq 'noxos login:' "$out/boot.ttyS0"; then echo "KURULU_SISTEM_ACILDI"; else echo "KURULU_SISTEM_ACILMADI"; tail -30 "$out/boot.ttyS0"; exit 1; fi
