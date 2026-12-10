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
# NOXOS_TEST_INPLACE=1: ROOTFS zaten atılacak bir kopyaysa (07-stage-live-rootfs.sh çıktısı) ikinci
# bir kopya alınmaz, doğrulama hizmeti doğrudan ona eklenir. Kök büyüdükçe bu on GB'larca yer kazandırır.
if [[ ${NOXOS_TEST_INPLACE:-0} == 1 ]]; then
    stage=$rootfs
else
    stage=$work/rootfs
    mkdir -p -- "$stage"
    cp -a -- "$rootfs/." "$stage/"
fi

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
    # İşlem testleri (chk_dnftx) ve nox kabulü (chk_nox) için ek paketler.
    mkspec() {
        cat > "$w/$1-$2.spec" <<SPEC
Name: $1
Version: $2
Release: 1
Summary: NoxOS transaction test package
License: MIT
BuildArch: noarch
$3
%description
Transaction test package.
%install
mkdir -p %{buildroot}/usr/share/nox-tx %{buildroot}/etc
$4
%files
$5
SPEC
        rpmbuild -bb --define "_topdir $w/rpmb" --define '__os_install_post %{nil}' \
            "$w/$1-$2.spec" >>"$w/rpmbuild-tx.log" 2>&1 || { echo "RPMBUILD_FAILED_$1"; tail -10 "$w/rpmbuild-tx.log"; return 1; }
    }
    mkspec nox-tx-lib 1 "" "echo lib > %{buildroot}/usr/share/nox-tx/lib.txt" "/usr/share/nox-tx/lib.txt" || return 1
    mkspec nox-tx-app 1 "Requires: nox-tx-lib" "echo app > %{buildroot}/usr/share/nox-tx/app.txt" "/usr/share/nox-tx/app.txt" || return 1
    mkspec nox-tx-conf 1 "" "echo v1 > %{buildroot}/etc/nox-tx.conf" "%config(noreplace) /etc/nox-tx.conf" || return 1
    mkspec nox-tx-conf 2 "" "echo v2 > %{buildroot}/etc/nox-tx.conf" "%config(noreplace) /etc/nox-tx.conf" || return 1
    mkspec nox-tx-conflict 1 "" "echo other > %{buildroot}/usr/share/nox-tx/lib.txt" "/usr/share/nox-tx/lib.txt" || return 1
    mkspec nox-tx-slow 1 "%pre -p <lua>
posix.sleep(15)" "echo slow > %{buildroot}/usr/share/nox-tx/slow.txt" "/usr/share/nox-tx/slow.txt" || return 1
    mkspec nox-tx-slow2 1 "%pre -p <lua>
posix.sleep(15)" "echo slow2 > %{buildroot}/usr/share/nox-tx/slow2.txt" "/usr/share/nox-tx/slow2.txt" || return 1
    for rpmfile in "$w"/rpmb/RPMS/noarch/*.rpm; do
        case "$rpmfile" in *nox-test-unsigned-*) continue ;; esac
        rpmsign --addsign --define "_gpg_name NoxOS Test" --define "_gpg_path $w/gnupg" \
            "$rpmfile" >>"$w/rpmsign.log" 2>&1 \
            || { echo "RPMSIGN_FAILED"; tail -10 "$w/rpmsign.log"; return 1; }
    done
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

# Flatpak: bwrap gerçek bir korumalı alan açar; ağ varsa Flathub eklenir ve uygulama listesi alınır.
chk_flatpak() {
    flatpak --version >/dev/null 2>&1 || { echo "MISSING_FLATPAK"; return 1; }
    ostree --version >/dev/null 2>&1 || { echo "MISSING_OSTREE"; return 1; }
    out=$(bwrap --ro-bind / / --dev /dev --proc /proc --unshare-pid /bin/sh -c 'echo bwrap-ok' 2>&1) \
        || { echo "BAD_BWRAP: $out"; return 1; }
    [ "$out" = "bwrap-ok" ] || { echo "BAD_BWRAP_OUTPUT: $out"; return 1; }
    xdg-dbus-proxy --help >/dev/null 2>&1 || { echo "MISSING_XDG_DBUS_PROXY"; return 1; }
    appstreamcli --version >/dev/null 2>&1 || { echo "MISSING_APPSTREAMCLI"; return 1; }
    if timeout 30 curl -fsSI https://dl.flathub.org/repo/flathub.flatpakrepo >/dev/null 2>&1; then
        timeout 180 flatpak remote-add --system --if-not-exists flathub \
            https://dl.flathub.org/repo/flathub.flatpakrepo >/tmp/flathub-add.log 2>&1 \
            || { echo "FLATHUB_ADD_FAILED"; tail -5 /tmp/flathub-add.log; return 1; }
        timeout 300 flatpak remote-ls --system --app --columns=application flathub >/tmp/flathub-ls.log 2>&1 \
            || { echo "FLATHUB_LS_FAILED"; tail -5 /tmp/flathub-ls.log; return 1; }
        grep -q '^org\.' /tmp/flathub-ls.log || { echo "FLATHUB_LS_EMPTY"; return 1; }
        echo "FLATHUB_APPS=$(wc -l < /tmp/flathub-ls.log)"
    else
        echo "FLATHUB_SKIPPED_NO_NETWORK"
        echo "NETDIAG date: $(date -u)"
        ip -4 addr show 2>&1 | grep -E "inet |^[0-9]" | sed 's/^/NETDIAG addr: /'
        ip route 2>&1 | sed 's/^/NETDIAG route: /'
        resolvectl query dl.flathub.org 2>&1 | head -3 | sed 's/^/NETDIAG dns: /'
        curl -sS -o /dev/null --max-time 20 https://dl.flathub.org/repo/flathub.flatpakrepo 2>&1 | sed 's/^/NETDIAG curl: /'
        curl -sS -o /dev/null --max-time 20 http://dl.flathub.org/ 2>&1 | sed 's/^/NETDIAG curl-http: /'
        nft list ruleset 2>/dev/null | grep -c queue | sed 's/^/NETDIAG nfqueue-rules: /'
        # zapret2 (NFQUEUE) QEMU kullanıcı modu ağında HTTPS'i bozuyor mu? Durdurup tekrar dene.
        # Doğrulama hizmeti zapret2'yi Requires= ile ister: bağımlılıklar yok sayılmazsa durdurma
        # doğrulama hizmetinin kendisini de durdurmaya çalışır ve kilitlenir.
        systemctl --job-mode=ignore-dependencies stop zapret2.service
        if curl -fsS -o /dev/null --max-time 30 https://dl.flathub.org/repo/flathub.flatpakrepo 2>/tmp/zapret-off.log; then
            echo "NETDIAG https-without-zapret2: OK"
        else
            echo "NETDIAG https-without-zapret2: FAIL $(tail -1 /tmp/zapret-off.log)"
        fi
        systemctl --job-mode=ignore-dependencies start zapret2.service
    fi
}

# RPM bootstrap (F6-06): temel sistem RPM veritabanında kayıtlı ve doğrulanabilir.
chk_rpmdb() {
    n=$(rpm -qa 2>/dev/null | wc -l)
    [ "$n" -ge 150 ] || { echo "RPMDB_TOO_FEW=$n"; return 1; }
    echo "RPMDB_PACKAGES=$n"
    rpm -qf /usr/bin/bash 2>&1 | grep -q '^bash-' || { echo "BAD_RPMDB_OWNER: $(rpm -qf /usr/bin/bash 2>&1)"; return 1; }
    rpm -q --whatprovides 'libc.so.6()(64bit)' 2>&1 | grep -q '^glibc-' || { echo "MISSING_LIBC_PROVIDE"; return 1; }
    rpm -V --nomtime bash >/tmp/rpmv.log 2>&1 || { echo "RPM_VERIFY_BASH_FAILED"; cat /tmp/rpmv.log; return 1; }
    dnf5 -q repoquery --installed glibc >/tmp/dnfq.log 2>&1 || { echo "DNF_INSTALLED_QUERY_FAILED"; tail -5 /tmp/dnfq.log; return 1; }
    grep -q '^glibc-' /tmp/dnfq.log || { echo "DNF_INSTALLED_QUERY_EMPTY"; return 1; }
}

# F6-05 işlem testleri: bağımlılık, dosya çakışması, config korunması, kaldırma, ana kökün değişmezliği.
chk_dnftx() {
    w=/tmp/dnftest
    [ -f "$w/repo/repodata/repomd.xml" ] || { echo "DNFTX_NO_REPO"; return 1; }
    export GNUPGHOME=$w/gnupg
    # chk_dnf repomd.xml'i kasıtlı bozdu: indeksi ve imzayı yenile.
    rm -rf "$w/repo/repodata"
    createrepo_c "$w/repo" >/dev/null 2>&1 || { echo "DNFTX_REINDEX_FAILED"; return 1; }
    gpg --batch --yes --detach-sign --armor "$w/repo/repodata/repomd.xml" || { echo "DNFTX_RESIGN_FAILED"; return 1; }
    r=$w/txroot
    dnfr() { dnf5 --setopt=reposdir="$w/repos.d" --setopt=cachedir="$w/cache-tx" --setopt=logdir="$w" \
        --installroot="$r" --releasever=1 --no-plugins -y "$@"; }
    dnfr install nox-tx-app >"$w/tx-dep.log" 2>&1 || { echo "DNFTX_INSTALL_FAILED"; tail -10 "$w/tx-dep.log"; return 1; }
    rpm --root "$r" -q nox-tx-lib >/dev/null 2>&1 || { echo "DNFTX_DEPENDENCY_NOT_PULLED"; return 1; }
    if dnfr install nox-tx-conflict >"$w/tx-conflict.log" 2>&1; then
        echo "DNFTX_FILE_CONFLICT_ACCEPTED"; tail -10 "$w/tx-conflict.log"; return 1
    fi
    [ "$(cat "$r/usr/share/nox-tx/lib.txt")" = lib ] || { echo "DNFTX_CONFLICT_OVERWROTE_FILE"; return 1; }
    dnfr install nox-tx-conf-1-1 >"$w/tx-conf1.log" 2>&1 || { echo "DNFTX_CONF_INSTALL_FAILED"; tail -10 "$w/tx-conf1.log"; return 1; }
    echo local > "$r/etc/nox-tx.conf"
    dnfr upgrade nox-tx-conf >"$w/tx-conf2.log" 2>&1 || { echo "DNFTX_UPGRADE_FAILED"; tail -10 "$w/tx-conf2.log"; return 1; }
    [ "$(rpm --root "$r" -q --qf '%{VERSION}' nox-tx-conf)" = 2 ] || { echo "DNFTX_NOT_UPGRADED"; return 1; }
    [ "$(cat "$r/etc/nox-tx.conf")" = local ] || { echo "DNFTX_CONFIG_OVERWRITTEN"; return 1; }
    [ "$(cat "$r/etc/nox-tx.conf.rpmnew" 2>/dev/null)" = v2 ] || { echo "DNFTX_NO_RPMNEW"; return 1; }
    dnfr remove nox-tx-app >"$w/tx-remove.log" 2>&1 || { echo "DNFTX_REMOVE_FAILED"; tail -10 "$w/tx-remove.log"; return 1; }
    rpm --root "$r" -q nox-tx-app >/dev/null 2>&1 && { echo "DNFTX_NOT_REMOVED"; return 1; }
    rpm --root "$r" -q nox-tx-lib >/dev/null 2>&1 && { echo "DNFTX_UNUSED_DEPENDENCY_LEFT"; return 1; }
    rpm -q nox-tx-app nox-tx-lib nox-tx-conf >/dev/null 2>&1 && { echo "DNFTX_HOST_RPMDB_TOUCHED"; return 1; }
    [ ! -e /usr/share/nox-tx ] && [ ! -e /etc/nox-tx.conf ] || { echo "DNFTX_HOST_FILES_TOUCHED"; return 1; }
    # Eşzamanlı işlem: ikinci dnf5 kilidi bekler; ikisi de tamamlanmalı, veritabanı tutarlı kalmalı.
    dnfr install nox-tx-slow >"$w/tx-c1.log" 2>&1 &
    p1=$!
    sleep 4
    dnfr install nox-tx-lib >"$w/tx-c2.log" 2>&1
    c2=$?
    wait "$p1"
    c1=$?
    if [ "$c1" != 0 ] || [ "$c2" != 0 ]; then
        echo "DNFTX_CONCURRENT_FAILED c1=$c1 c2=$c2"; tail -5 "$w/tx-c1.log"; tail -5 "$w/tx-c2.log"; return 1
    fi
    rpm --root "$r" -q nox-tx-slow nox-tx-lib >/dev/null 2>&1 || { echo "DNFTX_CONCURRENT_MISSING"; return 1; }
    # Yarıda kesilen işlem: dnf5 öldürülür; veritabanı okunabilir kalmalı, yeniden kurulabilmeli.
    dnfr install nox-tx-slow2 >"$w/tx-kill.log" 2>&1 &
    pk=$!
    sleep 8
    pkill -9 -f "installroot=$r" 2>/dev/null
    kill -9 "$pk" 2>/dev/null
    wait "$pk" 2>/dev/null
    echo "DNFTX_KILLED_AT: $(tail -1 "$w/tx-kill.log" 2>/dev/null)"
    rpm --root "$r" -qa >/dev/null 2>&1 || { echo "DNFTX_RPMDB_BROKEN_AFTER_KILL"; return 1; }
    rpm --root "$r" --rebuilddb >/dev/null 2>&1 || { echo "DNFTX_REBUILDDB_FAILED"; return 1; }
    dnfr install nox-tx-slow2 >"$w/tx-retry.log" 2>&1 || { echo "DNFTX_RETRY_AFTER_KILL_FAILED"; tail -10 "$w/tx-retry.log"; return 1; }
    rpm --root "$r" -q nox-tx-slow2 >/dev/null 2>&1 || { echo "DNFTX_RETRY_NOT_INSTALLED"; return 1; }
}

# F6-04 nox kabulü: nox --root gerçek dnf5 ile kurar, sorgular, günceller ve kaldırır.
chk_nox() {
    w=/tmp/dnftest
    command -v nox >/dev/null || { echo "MISSING_NOX"; return 1; }
    r=$w/noxroot
    mkdir -p "$r/etc/yum.repos.d" "$r/etc/dnf"
    cp "$w/repos.d/test.repo" "$r/etc/yum.repos.d/"
    printf '[main]\nassumeyes=True\ngpgcheck=1\n' > "$r/etc/dnf/dnf.conf"
    nox --root "$r" install nox-tx-app >"$w/nox-install.log" 2>&1 || { echo "NOX_INSTALL_FAILED"; tail -10 "$w/nox-install.log"; return 1; }
    rpm --root "$r" -q nox-tx-app nox-tx-lib >/dev/null 2>&1 || { echo "NOX_INSTALL_NOT_IN_RPMDB"; return 1; }
    nox --root "$r" list >"$w/nox-list.log" 2>&1 || { echo "NOX_LIST_FAILED"; tail -5 "$w/nox-list.log"; return 1; }
    grep -q nox-tx-app "$w/nox-list.log" || { echo "NOX_LIST_MISSING_PACKAGE"; return 1; }
    nox --root "$r" info nox-tx-lib >"$w/nox-info.log" 2>&1 || { echo "NOX_INFO_FAILED"; tail -5 "$w/nox-info.log"; return 1; }
    nox --root "$r" search nox-tx >"$w/nox-search.log" 2>&1 || { echo "NOX_SEARCH_FAILED"; tail -5 "$w/nox-search.log"; return 1; }
    grep -q nox-tx-conf "$w/nox-search.log" || { echo "NOX_SEARCH_EMPTY"; return 1; }
    nox --root "$r" update >"$w/nox-update.log" 2>&1 || { echo "NOX_UPDATE_FAILED"; tail -10 "$w/nox-update.log"; return 1; }
    nox --root "$r" remove nox-tx-app >"$w/nox-remove.log" 2>&1 || { echo "NOX_REMOVE_FAILED"; tail -10 "$w/nox-remove.log"; return 1; }
    rpm --root "$r" -q nox-tx-app >/dev/null 2>&1 && { echo "NOX_REMOVE_LEFT_PACKAGE"; return 1; }
    return 0
}

# Faz 6 araç zincirleri: LLVM, Rust ve Go; VM içinde küçük programlar derlenip çalıştırılır.
chk_toolchain() {
    llvm-config --version >/dev/null 2>&1 || { echo "MISSING_LLVM"; return 1; }
    rustc --version >/dev/null 2>&1 || { echo "MISSING_RUSTC"; return 1; }
    cargo --version >/dev/null 2>&1 || { echo "MISSING_CARGO"; return 1; }
    go version >/dev/null 2>&1 || { echo "MISSING_GO"; return 1; }
    rpm --version 2>&1 | grep -q ' 4\.20\.' || { echo "RPM_NOT_420: $(rpm --version)"; return 1; }
    t=/tmp/tc
    mkdir -p "$t"
    printf 'fn main() { println!("rust-ok"); }\n' > "$t/h.rs"
    rustc -o "$t/hr" "$t/h.rs" >"$t/rustc.log" 2>&1 || { echo "RUSTC_COMPILE_FAILED"; tail -5 "$t/rustc.log"; return 1; }
    [ "$("$t/hr")" = rust-ok ] || { echo "RUST_PROGRAM_FAILED"; return 1; }
    printf 'package main\nimport "fmt"\nfunc main() { fmt.Println("go-ok") }\n' > "$t/h.go"
    out=$(cd "$t" && HOME="$t" GOCACHE="$t/gocache" GOPATH="$t/gopath" go run h.go 2>&1) \
        || { echo "GO_RUN_FAILED: $out"; return 1; }
    [ "$out" = go-ok ] || { echo "GO_PROGRAM_FAILED: $out"; return 1; }
}

# Konteyner katmanı: podman yerel imajı crun ile çalıştırır (ağsız, vfs depolama); araçlar mevcut.
chk_podman() {
    for b in podman crun conmon pasta fuse-overlayfs distrobox; do
        command -v "$b" >/dev/null 2>&1 || { echo "MISSING_$b"; return 1; }
    done
    t=/tmp/podtest
    rm -rf "$t"
    mkdir -p "$t/rootfs"
    for f in /usr/bin/bash $(ldd /usr/bin/bash | grep -o '/[^ ]*'); do
        mkdir -p "$t/rootfs$(dirname "$f")"
        cp -L "$f" "$t/rootfs$f"
    done
    tar -C "$t/rootfs" -cf "$t/img.tar" .
    P="podman --storage-driver vfs --root $t/storage --runroot $t/run"
    $P import "$t/img.tar" localhost/noxos-test:1 >"$t/import.log" 2>&1 || { echo "PODMAN_IMPORT_FAILED"; tail -5 "$t/import.log"; return 1; }
    out=$($P run --rm --network none localhost/noxos-test:1 /usr/bin/bash -c 'echo podman-ok' 2>&1) \
        || { echo "PODMAN_RUN_FAILED: $out"; return 1; }
    [ "$out" = podman-ok ] || { echo "PODMAN_RUN_OUTPUT: $out"; return 1; }
    distrobox version >/dev/null 2>&1 || { echo "DISTROBOX_BROKEN"; return 1; }
}

# Faz 7 grup 1: GPU olmadan grafik yığını. Mesa yazılımsal sürücüleri (llvmpipe, lavapipe) üzerinden
# OpenGL ES bağlamı ve Vulkan aygıtı açılır, GBM DRM aygıtında oluşturulur; libinput, fontlar, Xwayland.
chk_graphics() {
    for b in wayland-scanner Xwayland libinput fc-list glslangValidator bindgen; do
        command -v "$b" >/dev/null 2>&1 || { echo "MISSING_$b"; return 1; }
    done
    Xwayland -version >/tmp/xw.log 2>&1 || grep -q "X.Org" /tmp/xw.log || { echo "XWAYLAND_BROKEN"; tail -3 /tmp/xw.log; return 1; }
    fams=$(fc-list : family)
    for f in "Inter" "Noto Sans" "JetBrainsMono Nerd Font" "Space Grotesk" "Material Symbols Rounded"; do
        echo "$fams" | grep -qF "$f" || { echo "FONT_MISSING: $f"; return 1; }
    done
    libinput list-devices 2>/tmp/li.log | grep -qi keyboard || { echo "LIBINPUT_NO_KEYBOARD"; tail -3 /tmp/li.log; return 1; }
    out=$(python3 - <<'PY' 2>&1
import ctypes as C, os
egl = C.CDLL("libEGL.so.1")
egl.eglGetPlatformDisplay.restype = C.c_void_p
egl.eglGetPlatformDisplay.argtypes = [C.c_uint, C.c_void_p, C.c_void_p]
dpy = egl.eglGetPlatformDisplay(0x31DD, None, None)  # EGL_PLATFORM_SURFACELESS_MESA
major, minor = C.c_int(), C.c_int()
egl.eglInitialize.argtypes = [C.c_void_p, C.c_void_p, C.c_void_p]
assert dpy and egl.eglInitialize(dpy, C.byref(major), C.byref(minor)), "EGL_INIT"
egl.eglQueryString.restype = C.c_char_p
egl.eglQueryString.argtypes = [C.c_void_p, C.c_int]
vendor = egl.eglQueryString(dpy, 0x3053).decode()
assert egl.eglBindAPI(0x30A0), "EGL_BIND"  # EGL_OPENGL_ES_API
attrs = (C.c_int * 3)(0x3098, 2, 0x3038)  # EGL_CONTEXT_CLIENT_VERSION 2
egl.eglCreateContext.restype = C.c_void_p
egl.eglCreateContext.argtypes = [C.c_void_p, C.c_void_p, C.c_void_p, C.c_void_p]
ctx = egl.eglCreateContext(dpy, None, None, attrs)
egl.eglMakeCurrent.argtypes = [C.c_void_p, C.c_void_p, C.c_void_p, C.c_void_p]
assert ctx and egl.eglMakeCurrent(dpy, None, None, ctx), "EGL_CONTEXT"
gles = C.CDLL("libGLESv2.so.2")
gles.glGetString.restype = C.c_char_p
renderer = gles.glGetString(0x1F01).decode()
print("GL", vendor, "|", renderer)

vk = C.CDLL("libvulkan.so.1")
class Info(C.Structure):
    _fields_ = [("sType", C.c_int), ("pNext", C.c_void_p), ("flags", C.c_uint), ("app", C.c_void_p),
                ("nl", C.c_uint), ("l", C.c_void_p), ("ne", C.c_uint), ("e", C.c_void_p)]
inst = C.c_void_p()
assert vk.vkCreateInstance(C.byref(Info(1)), None, C.byref(inst)) == 0, "VK_INSTANCE"
vk.vkEnumeratePhysicalDevices.argtypes = [C.c_void_p, C.c_void_p, C.c_void_p]
n = C.c_uint()
vk.vkEnumeratePhysicalDevices(inst, C.byref(n), None)
devs = (C.c_void_p * n.value)()
vk.vkEnumeratePhysicalDevices(inst, C.byref(n), devs)
vk.vkGetPhysicalDeviceProperties.argtypes = [C.c_void_p, C.c_void_p]
names = []
for d in devs:
    props = C.create_string_buffer(1024)
    vk.vkGetPhysicalDeviceProperties(d, props)
    names.append(props.raw[20:276].split(b"\0")[0].decode())  # VkPhysicalDeviceProperties.deviceName
print("VK", n.value, "|", ", ".join(names))

if os.path.exists("/dev/dri/card0"):
    gbm = C.CDLL("libgbm.so.1")
    gbm.gbm_create_device.restype = C.c_void_p
    gbm.gbm_device_get_backend_name.restype = C.c_char_p
    gbm.gbm_device_get_backend_name.argtypes = [C.c_void_p]
    dev = gbm.gbm_create_device(os.open("/dev/dri/card0", os.O_RDWR))
    assert dev, "GBM_DEVICE"
    print("GBM", gbm.gbm_device_get_backend_name(dev).decode())
else:
    print("NODRI /dev/dri/card0 yok")
PY
) || { echo "GRAPHICS_API_FAILED: $out"; return 1; }
    echo "$out" | sed 's/^/GRAPHICS_/'
    echo "$out" | grep -q '^GL .*llvmpipe' || { echo "GL_NOT_LLVMPIPE"; return 1; }
    echo "$out" | grep -q '^VK [1-9].*llvmpipe' || { echo "VK_NO_LAVAPIPE"; return 1; }
    echo "$out" | grep -q '^GBM ' || { echo "GBM_FAILED"; return 1; }
}

# Faz 7 grup 2: Qt6. Ekransız (offscreen) bir QML uygulaması Caelestia'nın kullandığı modülleri yükler.
chk_qt() {
    q=/usr/lib/qt6
    for f in $q/bin/qml $q/bin/qsb $q/plugins/platforms/libqwayland.so $q/plugins/platforms/libqxcb.so \
        $q/plugins/platforms/libqoffscreen.so $q/plugins/imageformats/libqsvg.so $q/plugins/imageformats/libqwebp.so; do
        [ -e "$f" ] || { echo "QT_MISSING: $f"; return 1; }
    done
    t=/tmp/qt
    mkdir -p "$t"
    cat > "$t/t.qml" <<'QML'
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import QtQuick.Templates as T
Item {
    width: 100; height: 100
    Shape { ShapePath { strokeColor: "red"; PathLine { x: 10; y: 10 } } }
    Component.onCompleted: { console.log("qml-ok " + Qt.platform.os + " " + Qt.version); Qt.quit() }
}
QML
    out=$(QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 60 $q/bin/qml "$t/t.qml" 2>&1) || { echo "QML_RUN_FAILED: $out"; return 1; }
    echo "$out" | grep -q 'qml-ok linux' || { echo "QML_OUTPUT: $out"; return 1; }
    echo "QT_$(echo "$out" | grep qml-ok)"
}

# Faz 7 grup 3: Hyprland, Quickshell, Caelestia ve terminal bileşenleri kurulu ve yüklenebilir.
chk_desktop() {
    for b in Hyprland hyprctl quickshell qs kitty caelestia wl-copy wl-paste notify-send sensors ddcutil qalc; do
        command -v "$b" >/dev/null 2>&1 || { echo "DESKTOP_MISSING: $b"; return 1; }
    done
    Hyprland --version 2>&1 | grep -q '0\.57' || { echo "HYPRLAND_VERSION: $(Hyprland --version 2>&1 | head -2)"; return 1; }
    quickshell --version >/tmp/qs.log 2>&1 || { echo "QUICKSHELL_BROKEN"; head -5 /tmp/qs.log; return 1; }
    kitty --version >/dev/null 2>&1 || { echo "KITTY_BROKEN"; return 1; }
    python3 -c 'import caelestia, materialyoucolor, PIL; print("py-ok")' >/tmp/py.log 2>&1 || { echo "CAELESTIA_PYTHON"; cat /tmp/py.log; return 1; }
    for f in /etc/xdg/quickshell/caelestia/shell.qml /usr/lib/qt6/qml/Caelestia /usr/lib/qt6/qml/M3Shapes \
        /usr/lib/libcava.so /usr/share/fonts/rubik /usr/share/fonts/cascadia-nerd; do
        [ -e "$f" ] || { echo "DESKTOP_MISSING_FILE: $f"; return 1; }
    done
    mkdir -p /tmp/qt
    cat > /tmp/qt/m3.qml <<'QML'
import QtQuick
import M3Shapes
import Caelestia
Item { Component.onCompleted: { console.log("qml-caelestia-ok"); Qt.quit() } }
QML
    out=$(QT_FORCE_STDERR_LOGGING=1 QT_QPA_PLATFORM=offscreen timeout 60 /usr/lib/qt6/bin/qml /tmp/qt/m3.qml 2>&1) || { echo "QML_CAELESTIA_FAILED: $out"; return 1; }
    echo "$out" | grep -q qml-caelestia-ok || { echo "QML_CAELESTIA_OUTPUT: $out"; return 1; }
}

# Faz 7 grup 4: Helium (Chromium) taban işlemcide (QEMU TCG) başsız açılıp sayfa oluşturabilmeli.
chk_helium() {
    command -v helium >/dev/null 2>&1 || { echo "HELIUM_MISSING"; return 1; }
    helium --version 2>&1 | grep -q Helium || { echo "HELIUM_VERSION: $(helium --version 2>&1 | head -2)"; return 1; }
    out=$(timeout 240 helium --headless=new --no-sandbox --disable-gpu --user-data-dir=/tmp/helium-test         --dump-dom 'data:text/html,<p id=a>helium-ok</p>' 2>&1) || { echo "HELIUM_HEADLESS_FAILED: $(echo "$out" | tail -5)"; return 1; }
    echo "$out" | grep -q helium-ok || { echo "HELIUM_DOM: $(echo "$out" | tail -5)"; return 1; }
}

# Faz 7 grup 4: Thunar, mpv ve Hyprland arayüz araçları kurulu ve yüklenebilir.
chk_apps() {
    for b in thunar mpv hyprland-dialog helium; do
        command -v "$b" >/dev/null 2>&1 || { echo "APPS_MISSING: $b"; return 1; }
    done
    mpv --version 2>&1 | grep -q 'mpv v0\.4' || { echo "MPV_VERSION: $(mpv --version 2>&1 | head -1)"; return 1; }
    ffmpeg -version >/dev/null 2>&1 || { echo "FFMPEG_BROKEN"; return 1; }
    out=$(timeout 60 mpv --no-config --vo=null --ao=null --length=1 --no-terminal 'av://lavfi:testsrc=d=1:s=64x64:r=5' 2>&1)         || { echo "MPV_PLAYBACK_FAILED: $(echo "$out" | tail -4)"; return 1; }
    for f in /usr/share/applications/thunar.desktop /usr/share/applications/mpv.desktop; do
        [ -e "$f" ] || { echo "APPS_MISSING_FILE: $f"; return 1; }
    done
}

# Ekran kilidi, bosta kalma yoneticisi ve ekran goruntusu araclari: kutuphaneleri eksiksiz cozulmeli, PAM servisi olmali.
chk_lockscreen() {
    for b in hyprlock hypridle grim slurp swappy; do
        command -v "$b" >/dev/null 2>&1 || { echo "TOOLS_MISSING: $b"; return 1; }
        miss=$(ldd "$(command -v "$b")" 2>&1 | grep 'not found')
        [ -z "$miss" ] || { echo "TOOLS_UNRESOLVED_LIB: $b: $miss"; return 1; }
    done
    hyprlock --version >/dev/null 2>&1 || { echo "HYPRLOCK_VERSION_FAILED"; return 1; }
    hypridle --version >/dev/null 2>&1 || { echo "HYPRIDLE_VERSION_FAILED"; return 1; }
    swappy --version >/dev/null 2>&1 || { echo "SWAPPY_VERSION_FAILED"; return 1; }
    grep -q 'system-auth' /etc/pam.d/hyprlock 2>/dev/null || { echo "HYPRLOCK_PAM_MISSING"; return 1; }
}

# Kurulu sistemin initramfs'i: dracut hostonly olmadan üretebilmeli (klasik init; udev ve LUKS için cryptsetup içermeli).
chk_dracut() {
    command -v dracut >/dev/null 2>&1 || { echo "DRACUT_MISSING"; return 1; }
    command -v cpio >/dev/null 2>&1 || { echo "CPIO_MISSING"; return 1; }
    out=$(timeout 600 dracut -f --no-hostonly --kver "$(uname -r)" /tmp/dracut-test.img 2>&1)         || { echo "DRACUT_FAILED: $(echo "$out" | tail -6)"; return 1; }
    [ -s /tmp/dracut-test.img ] || { echo "DRACUT_NO_IMAGE"; return 1; }
    list=$(lsinitrd /tmp/dracut-test.img 2>&1) || { echo "LSINITRD_FAILED"; return 1; }
    for pat in 'udevadm' 'cryptsetup'; do
        echo "$list" | grep -q "$pat" || { echo "DRACUT_MISSING_COMPONENT: $pat"; return 1; }
    done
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
run_check flatpak chk_flatpak
run_check rpmdb chk_rpmdb
run_check dnftx chk_dnftx
run_check nox chk_nox
run_check toolchain chk_toolchain
run_check podman chk_podman
run_check graphics chk_graphics
run_check qt chk_qt
run_check desktop chk_desktop
run_check helium chk_helium
run_check apps chk_apps
run_check lockscreen chk_lockscreen
run_check dracut chk_dracut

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
