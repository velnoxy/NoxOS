#!/bin/bash
set -euo pipefail
export LC_ALL=C

[[ $EUID == 0 && $# == 5 && $3 =~ ^[A-Za-z0-9._+-]+$ ]] || {
    printf 'Kullanım: test-phase5-services.sh ROOTFS KERNEL KERNEL_SÜRÜMÜ MODÜL_KÖKÜ|- ÇIKTI\n' >&2
    exit 1
}

rootfs=$(realpath -e -- "$1")
kernel=$(realpath -e -- "$2")
release=$3
mod_root=$4
output=$(realpath -m -- "$5")
source_dir=$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")

mkdir -p -- "$output"
work=$(mktemp -d -- "$output/.noxos-p5-test.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage=$work/rootfs
mkdir -p -- "$stage"
cp -a -- "$rootfs/." "$stage/"

if [[ $mod_root != - ]]; then
    mod_root=$(realpath -e -- "$mod_root")
    src_mods=$mod_root/lib/modules/$release
    [[ -d $src_mods ]] || src_mods=$mod_root/usr/lib/modules/$release
    [[ -d $src_mods ]] || { printf 'Çekirdek modülleri bulunamadı: %s\n' "$mod_root" >&2; exit 1; }
    mkdir -p -- "$stage/usr/lib/modules"
    rm -rf -- "$stage/usr/lib/modules/$release"
    cp -a -- "$src_mods" "$stage/usr/lib/modules/$release"
    # Host'ta kmod olmayabilir (modules_install depmod'u atlar); bağımlılık dizinini hedef kökte üret.
    if [[ ! -f $stage/usr/lib/modules/$release/modules.dep ]]; then
        chroot "$stage" /usr/sbin/depmod -a "$release"
    fi
fi

units=$stage/etc/systemd/system
mkdir -p -- "$units/multi-user.target.wants" "$stage/usr/libexec"

cat > "$stage/usr/libexec/noxos-phase5-verify" <<'EOF'
#!/bin/sh
exec > /dev/ttyS1 2>&1

# Hizmet başlatma zaman aşımına uğrarsa ya da başarısız olursa durumu ve günlüğü yazdır.
diag() {
    echo "DIAG $1"
    systemctl status "$1" --no-pager 2>&1 | tail -12
    journalctl -u "$1" --no-pager 2>&1 | tail -20
    systemctl list-jobs --no-pager 2>&1 | head -10
}

# Her kontrol bir işlev; başarısızlıklar toplanır ve en sonda tek seferde raporlanır.
FAILS=""
run_check() {
    name=$1
    shift
    if "$@"; then
        echo "CHECK_OK $name"
    else
        echo "CHECK_FAIL $name"
        FAILS="$FAILS $name"
    fi
}

chk_base() {
    root_mode=$(stat -c '%a' /)
    [ "$root_mode" = "755" ] || { echo "BAD_ROOT_MODE=$root_mode"; return 1; }
    for svc in systemd-resolved.service systemd-timesyncd.service systemd-networkd.service noxos-zram.service zapret2.service; do
        state=$(systemctl is-active "$svc" || true)
        echo "SVC $svc=$state"
        [ "$state" = "active" ] || return 1
    done
    grep -q '^/dev/zram0[[:space:]]' /proc/swaps || { echo "MISSING_ZRAM_SWAP"; cat /proc/swaps; return 1; }
    nft list table inet noxos_zapret2 >/dev/null || { echo "MISSING_ZAPRET2_NFT"; return 1; }
    [ -L /etc/resolv.conf ] || { echo "MISSING_RESOLV_SYMLINK"; return 1; }
    grep -Fxq noxos /etc/hostname || { echo "BAD_HOSTNAME"; return 1; }
    grep -q 'localhost noxos' /etc/hosts || { echo "BAD_HOSTS"; return 1; }
}

# D-Bus sistem veriyolu: busctl bağlantısı dbus.socket üzerinden dbus.service'i etkinleştirir.
chk_dbus() {
    busctl --system --no-pager list 2>&1 | grep -q 'org.freedesktop.systemd1' || { echo "MISSING_DBUS_SYSTEM_BUS"; return 1; }
    [ "$(systemctl is-active dbus.service)" = active ] || { echo "DBUS_NOT_ACTIVE"; return 1; }
    id messagebus >/dev/null || { echo "MISSING_MESSAGEBUS_USER"; return 1; }
}

# glib + pcre2: gdbus glib üzerinden sistem veriyoluna bağlanır.
chk_glib() {
    gio --version >/dev/null || { echo "MISSING_GLIB_GIO"; return 1; }
    printf 'abc\n' | pcre2grep -q 'a.c' || { echo "BAD_PCRE2"; return 1; }
    gdbus call --system --dest org.freedesktop.DBus --object-path /org/freedesktop/DBus \
        --method org.freedesktop.DBus.ListNames 2>&1 | grep -q 'org.freedesktop.systemd1' ||
        { echo "BAD_GLIB_GDBUS"; return 1; }
}

# iwd + sanal Wi-Fi: mac80211_hwsim bir wlan aygıtı oluşturur, iwd onu D-Bus üzerinden görmeli.
chk_iwd() {
    modprobe mac80211_hwsim radios=1 || { echo "MISSING_HWSIM_MODULE"; return 1; }
    timeout 60 systemctl start iwd.service || { echo "IWD_START_FAILED"; diag iwd.service; return 1; }
    n=0
    while [ "$n" -lt 30 ]; do
        iwctl device list 2>&1 | grep -q wlan && break
        n=$((n + 1))
        sleep 1
    done
    iwctl device list 2>&1 | grep -q wlan || {
        echo "BAD_IWD_NO_DEVICE"
        iwctl device list 2>&1 | tail -5
        journalctl -u iwd.service --no-pager 2>&1 | tail -15
        return 1
    }
}

# curl (OpenSSL) ve NetworkManager (iwd arka ucu): hizmet başlar ve sanal Wi-Fi aygıtını görür.
chk_nm() {
    curl --version 2>&1 | grep -q 'OpenSSL' || { echo "BAD_CURL_NO_OPENSSL"; return 1; }
    NetworkManager --version >/dev/null 2>&1 || { echo "MISSING_NETWORKMANAGER"; return 1; }
    timeout 60 systemctl start NetworkManager.service || {
        echo "NM_START_FAILED"
        systemctl status NetworkManager.service --no-pager 2>&1 | tail -15
        journalctl -u NetworkManager.service --no-pager 2>&1 | tail -15
        return 1
    }
    n=0
    while [ "$n" -lt 30 ]; do
        nmcli -t -f TYPE device 2>/dev/null | grep -q '^wifi' && break
        n=$((n + 1))
        sleep 1
    done
    nmcli -t -f TYPE device 2>/dev/null | grep -q '^wifi' || {
        echo "BAD_NM_NO_WIFI"
        nmcli device 2>&1 | tail -8
        journalctl -u NetworkManager.service --no-pager 2>&1 | tail -20
        return 1
    }
}

chk_tools() {
    sudo --version >/dev/null || return 1
    luajit -v >/dev/null || return 1
    mkfs.exfat -V 2>&1 | grep -q "exfatprogs version" || return 1
    ntfs-3g --version >/dev/null 2>&1 || return 1
    command -v mkfs.fat >/dev/null || return 1
}

# PipeWire + WirePlumber: ses sunucusu kök kullanıcı oturumunda başlar, WirePlumber ona bağlanır,
# pw-cli çekirdek bilgisini okuyabilir. ALSA kütüphanesi ve libsndfile de yüklenebilmeli.
chk_audio() {
    pipewire --version >/dev/null 2>&1 || { echo "MISSING_PIPEWIRE"; return 1; }
    wireplumber --version >/dev/null 2>&1 || { echo "MISSING_WIREPLUMBER"; return 1; }
    wpctl --help >/dev/null 2>&1 || { echo "MISSING_WPCTL"; return 1; }
    ldd /usr/bin/pw-cat 2>&1 | grep -q 'not found' && { echo "PW_CAT_MISSING_LIBS"; ldd /usr/bin/pw-cat; return 1; }
    ls /usr/lib/libasound.so.2 >/dev/null 2>&1 || { echo "MISSING_ALSA_LIB"; return 1; }
    export XDG_RUNTIME_DIR=/run/noxos-pw
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 0700 "$XDG_RUNTIME_DIR"
    pipewire >/run/noxos-pipewire.log 2>&1 &
    n=0
    while [ "$n" -lt 20 ]; do
        pw-cli info 0 >/dev/null 2>&1 && break
        n=$((n + 1))
        sleep 1
    done
    pw-cli info 0 >/dev/null 2>&1 || { echo "BAD_PIPEWIRE_NO_CORE"; tail -15 /run/noxos-pipewire.log; return 1; }
    wireplumber >/run/noxos-wireplumber.log 2>&1 &
    n=0
    while [ "$n" -lt 20 ]; do
        wpctl status >/dev/null 2>&1 && break
        n=$((n + 1))
        sleep 1
    done
    wpctl status >/dev/null 2>&1 || { echo "BAD_WIREPLUMBER_NO_STATUS"; tail -15 /run/noxos-wireplumber.log; return 1; }
}

# PAM: pam_unix yığını ve pam_systemd oturumu; su, PAM üzerinden hedef kullanıcıya geçebilmeli.
chk_pam() {
    [ -f /usr/lib/security/pam_unix.so ] || { echo "MISSING_PAM_UNIX"; return 1; }
    [ -f /etc/pam.d/system-auth ] || { echo "MISSING_PAM_CONFIG"; return 1; }
    ldd /usr/lib/security/pam_systemd.so 2>&1 | grep -q 'not found' && { echo "PAM_SYSTEMD_MISSING_LIBS"; return 1; }
    ldd /usr/lib/systemd/systemd-logind 2>&1 | grep -q libpam || { echo "LOGIND_NO_PAM"; return 1; }
    out=$(su -s /bin/sh -c 'echo pam-ok' nobody 2>&1) || { echo "BAD_SU_PAM: $out"; return 1; }
    [ "$out" = "pam-ok" ] || { echo "BAD_SU_OUTPUT: $out"; return 1; }
    ldd /usr/bin/passwd 2>&1 | grep -q libpam || { echo "SHADOW_NO_PAM"; return 1; }
}

# polkit: polkitd D-Bus üzerinden eylem listesini verir (systemd'nin politika dosyaları görünmeli).
chk_polkit() {
    pkaction --version >/dev/null 2>&1 || { echo "MISSING_PKACTION"; return 1; }
    timeout 60 systemctl start polkit.service || { echo "POLKIT_START_FAILED"; diag polkit.service; return 1; }
    pkaction --action-id org.freedesktop.systemd1.manage-units >/dev/null 2>&1 || { echo "BAD_POLKIT_ACTIONS"; return 1; }
}

# Disk: udisks2 hizmeti, cryptsetup/lvm2 araçları.
chk_storage() {
    cryptsetup --version >/dev/null 2>&1 || { echo "MISSING_CRYPTSETUP"; return 1; }
    lvm version >/dev/null 2>&1 || { echo "MISSING_LVM2"; return 1; }
    dmsetup --version >/dev/null 2>&1 || { echo "MISSING_DMSETUP"; return 1; }
    timeout 60 systemctl start udisks2.service || { echo "UDISKS2_START_FAILED"; diag udisks2.service; return 1; }
    udisksctl status >/dev/null 2>&1 || { echo "BAD_UDISKSCTL"; journalctl -u udisks2.service --no-pager 2>&1 | tail -10; return 1; }
}

# Güç: UPower ve power-profiles-daemon hizmetleri başlar.
chk_power() {
    timeout 60 systemctl start upower.service || { echo "UPOWER_START_FAILED"; diag upower.service; return 1; }
    upower -e >/dev/null 2>&1 || { echo "BAD_UPOWER"; return 1; }
    timeout 60 systemctl --job-mode=ignore-dependencies start power-profiles-daemon.service || { echo "PPD_START_FAILED"; diag power-profiles-daemon.service; return 1; }
    [ "$(systemctl is-active power-profiles-daemon.service)" = active ] || { echo "PPD_NOT_ACTIVE"; return 1; }
    brightnessctl --version >/dev/null 2>&1 || { echo "MISSING_BRIGHTNESSCTL"; return 1; }
}

# firewalld: hizmet D-Bus üzerinden çalışır; firewall-cmd --state "running" demeli.
chk_firewall() {
    timeout 60 systemctl --job-mode=ignore-dependencies start firewalld.service || { echo "FIREWALLD_START_FAILED"; diag firewalld.service; return 1; }
    n=0
    while [ "$n" -lt 20 ]; do
        [ "$(firewall-cmd --state 2>/dev/null)" = running ] && break
        n=$((n + 1))
        sleep 1
    done
    [ "$(firewall-cmd --state 2>/dev/null)" = running ] || { echo "BAD_FIREWALLD_STATE"; diag firewalld.service; return 1; }
}

# RPM/DNF5: yerel imzalı depo ile kurulum; imzasız paket ve bozuk repomd reddedilmeli (Faz 6 geçiş koşulu).
chk_dnf() {
    rpm --version >/dev/null 2>&1 || { echo "MISSING_RPM"; return 1; }
    dnf5 --version >/dev/null 2>&1 || { echo "MISSING_DNF5"; return 1; }
    createrepo_c --version >/dev/null 2>&1 || { echo "MISSING_CREATEREPO_C"; return 1; }
    gpg --version >/dev/null 2>&1 || { echo "MISSING_GPG"; return 1; }
    w=/tmp/dnftest
    mkdir -p "$w/gnupg" "$w/repo" "$w/repos.d" "$w/rpmb"
    chmod 700 "$w/gnupg"
    export GNUPGHOME=$w/gnupg
    gpg --batch --pinentry-mode loopback --passphrase '' \
        --quick-gen-key 'NoxOS Test <test@noxos.invalid>' ed25519 sign never >"$w/gpg.log" 2>&1 \
        || { echo "GPG_KEYGEN_FAILED"; tail -5 "$w/gpg.log"; return 1; }
    gpg --batch --export --armor > "$w/key.asc"
    for n in signed unsigned; do
        cat > "$w/nox-test-$n.spec" <<SPEC
Name: nox-test-$n
Version: 1
Release: 1
Summary: NoxOS dnf5 test package ($n)
License: MIT
BuildArch: noarch
%description
Test package.
%install
mkdir -p %{buildroot}/usr/share/nox-test
echo $n > %{buildroot}/usr/share/nox-test/$n
%files
/usr/share/nox-test/$n
SPEC
        rpmbuild -bb --define "_topdir $w/rpmb" --define '__os_install_post %{nil}' \
            "$w/nox-test-$n.spec" >"$w/rpmbuild-$n.log" 2>&1 \
            || { echo "RPMBUILD_FAILED_$n"; tail -10 "$w/rpmbuild-$n.log"; return 1; }
    done
    rpmsign --addsign --define "_gpg_name NoxOS Test" --define "_gpg_path $w/gnupg" \
        "$w/rpmb/RPMS/noarch/nox-test-signed-1-1.noarch.rpm" >"$w/rpmsign.log" 2>&1 \
        || { echo "RPMSIGN_FAILED"; tail -10 "$w/rpmsign.log"; return 1; }
    cp "$w"/rpmb/RPMS/noarch/*.rpm "$w/repo/"
    createrepo_c "$w/repo" >"$w/createrepo.log" 2>&1 || { echo "CREATEREPO_FAILED"; tail -5 "$w/createrepo.log"; return 1; }
    gpg --batch --yes --detach-sign --armor "$w/repo/repodata/repomd.xml" \
        || { echo "REPOMD_SIGN_FAILED"; return 1; }
    cat > "$w/repos.d/test.repo" <<REPO
[nox-test]
name=NoxOS test
baseurl=file://$w/repo
enabled=1
gpgcheck=1
repo_gpgcheck=1
gpgkey=file://$w/key.asc
REPO
    dnf() { dnf5 --setopt=reposdir="$w/repos.d" --setopt=cachedir="$w/cache" --setopt=logdir="$w" \
        --installroot="$w/root" --releasever=1 --no-plugins -y "$@"; }
    dnf install nox-test-signed >"$w/dnf-signed.log" 2>&1 \
        || { echo "DNF_INSTALL_SIGNED_FAILED"; tail -15 "$w/dnf-signed.log"; return 1; }
    [ "$(cat "$w/root/usr/share/nox-test/signed" 2>/dev/null)" = signed ] || { echo "DNF_SIGNED_FILE_MISSING"; return 1; }
    rpm --root "$w/root" -q nox-test-signed >/dev/null 2>&1 || { echo "RPMDB_MISSING_SIGNED"; return 1; }
    if dnf install nox-test-unsigned >"$w/dnf-unsigned.log" 2>&1; then
        echo "UNSIGNED_PACKAGE_WAS_ACCEPTED"; tail -10 "$w/dnf-unsigned.log"; return 1
    fi
    [ -e "$w/root/usr/share/nox-test/unsigned" ] && { echo "UNSIGNED_FILE_INSTALLED"; return 1; }
    # repomd.xml imzası geçersizse depo reddedilmeli.
    echo " " >> "$w/repo/repodata/repomd.xml"
    if dnf --refresh makecache >"$w/dnf-tamper.log" 2>&1; then
        echo "TAMPERED_REPOMD_WAS_ACCEPTED"; tail -10 "$w/dnf-tamper.log"; return 1
    fi
    dnf remove nox-test-signed >"$w/dnf-remove.log" 2>&1 || true
}

# Bluetooth, güvenlik duvarı bağlayıcıları, Git, CA paketi, önyükleme araçları, donanım yazılımı.
chk_system() {
    bluetoothctl --version >/dev/null 2>&1 || { echo "MISSING_BLUETOOTHCTL"; return 1; }
    git --version >/dev/null 2>&1 || { echo "MISSING_GIT"; return 1; }
    [ -s /etc/ssl/certs/ca-certificates.crt ] || { echo "MISSING_CA_BUNDLE"; return 1; }
    openssl verify -CAfile /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt >/dev/null 2>&1 || true
    ls /etc/ssl/certs/*.0 >/dev/null 2>&1 || { echo "MISSING_CA_HASH_LINKS"; return 1; }
    efibootmgr --version >/dev/null 2>&1 || { echo "MISSING_EFIBOOTMGR"; return 1; }
    [ -f /usr/share/shim/shimx64.efi ] || { echo "MISSING_SHIM"; return 1; }
    plymouth --help >/dev/null 2>&1 || { echo "MISSING_PLYMOUTH"; return 1; }
    python3 -c 'import dbus, gi, nftables' 2>&1 || { echo "BAD_FIREWALLD_PY_DEPS"; return 1; }
    [ -f /usr/lib/firmware/regulatory.db ] || { echo "MISSING_REGULATORY_DB"; return 1; }
    ls /usr/lib/firmware/intel/iwlwifi/* >/dev/null 2>&1 || { echo "MISSING_IWLWIFI_FW"; return 1; }
    ls /usr/lib/firmware/intel-ucode/* >/dev/null 2>&1 || { echo "MISSING_INTEL_UCODE"; return 1; }
    ls /usr/lib/firmware/amd-ucode/* >/dev/null 2>&1 || { echo "MISSING_AMD_UCODE"; return 1; }
}

run_check base chk_base
run_check dbus chk_dbus
run_check glib chk_glib
run_check iwd chk_iwd
run_check networkmanager chk_nm
run_check tools chk_tools
run_check audio chk_audio
run_check pam chk_pam
run_check polkit chk_polkit
run_check storage chk_storage
run_check power chk_power
run_check firewall chk_firewall
run_check system chk_system
run_check dnf chk_dnf

if [ -d "/usr/lib/modules/$(uname -r)" ]; then
    echo "NOXOS_MODULES_OK=$(uname -r)"
fi
if [ -n "$FAILS" ]; then
    echo "NOXOS_PHASE5_VM_FAILED:$FAILS"
else
    echo "NOXOS_PHASE5_VM_OK"
fi
systemctl poweroff --no-block
EOF
chmod 0755 "$stage/usr/libexec/noxos-phase5-verify"

cat > "$units/noxos-phase5-verify.service" <<'EOF'
[Unit]
Description=NoxOS Phase 5 Service Health Acceptance Test
After=systemd-resolved.service systemd-timesyncd.service systemd-networkd.service noxos-zram.service zapret2.service
Requires=systemd-resolved.service systemd-timesyncd.service systemd-networkd.service noxos-zram.service zapret2.service

[Service]
Type=oneshot
ExecStart=/usr/libexec/noxos-phase5-verify

[Install]
WantedBy=multi-user.target
EOF
ln -sfn ../noxos-phase5-verify.service "$units/multi-user.target.wants/noxos-phase5-verify.service"

bash "$source_dir/build-initramfs.sh" "$stage" "$work/initramfs.img"
bash "$source_dir/build-iso.sh" "$stage" "$kernel" "$work/initramfs.img" "$output/noxos-phase5-test.iso"

firmware=${OVMF_CODE:-/usr/share/OVMF/OVMF_CODE_4M.fd}
firmware_vars=${OVMF_VARS:-/usr/share/OVMF/OVMF_VARS_4M.fd}
cp -- "$firmware_vars" "$work/uefi-vars.fd"

for mode in bios uefi; do
    opts=()
    if [[ $mode == uefi ]]; then
        opts=(
            -drive "if=pflash,unit=0,format=raw,readonly=on,file=$firmware"
            -drive "if=pflash,unit=1,format=raw,file=$work/uefi-vars.fd"
        )
    fi
    log=$output/phase5-$mode.log
    vlog=$output/phase5-$mode.verify.log
    : > "$log"
    : > "$vlog"
    # ttyS0 konsoldur (getty/plymouth devralır, çıktı kaybolabilir); doğrulama sonuçları ayrı ttyS1'e yazılır.
    if ! timeout "${NOXOS_QEMU_TIMEOUT:-120}" qemu-system-x86_64 -machine "pc,accel=${NOXOS_QEMU_ACCEL:-tcg}" -m 1024 -display none \
        -serial "file:$log" -serial "file:$vlog" \
        -nic user,model=e1000 -no-reboot -boot d -cdrom "$output/noxos-phase5-test.iso" "${opts[@]}" ||
        ! grep -Fxq NOXOS_PHASE5_VM_OK < <(tr -d '\r' < "$vlog"); then
        tr -d '\r' < "$vlog" | tail -n 120 >&2
        echo '--- konsol (son 40 satır) ---' >&2
        tail -n 40 "$log" >&2
        printf '[HATA] Faz 5 VM doğrulaması başarısız (%s)\n' "$mode" >&2
        exit 1
    fi
    printf 'Faz 5 VM servis sağlığı doğrulandı: %s\n' "$mode"
done
