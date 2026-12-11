# NoxOS

<p align="center">
  <img src="assets/logo/noxos-logo-horizontal-transparent.svg" alt="NoxOS" width="320" />
</p>

NoxOS, **Linux From Scratch 12.4-systemd** ve BLFS tabanlı, sıfırdan derlenen bağımsız bir x86_64 Linux dağıtımıdır. Paket yönetimi **DNF5 / RPM** ile, masaüstü **Hyprland + Caelestia Shell** ile gelir. Proje geliştirme aşamasındadır: canlı ISO gerçek donanımda açılıp masaüstüne ulaşıyor, kurulum ve bazı donanım özellikleri hâlâ doğrulanıyor. Ayrıntılı durum ve kabul ölçütleri için [ROADMAP.md](ROADMAP.md).

---

## Durum

| Alan | Durum |
|---|---|
| Temel sistem (LFS 12.4-systemd) ve çekirdek 6.16.1 | Çalışıyor |
| Canlı ISO (UEFI + BIOS, hibrit, USB'ye doğrudan yazılabilir) | Gerçek laptopta (Lenovo 82XV) açılıyor |
| Masaüstü: Hyprland 0.57 (Lua yapılandırma), Quickshell, Caelestia Shell 2.5 | Çalışıyor |
| NVIDIA (açık çekirdek modülleri 620.73.04, ayrı GRUB girişi) | Gerçek donanımda çalışıyor |
| Kablolu ağ | Gerçek donanımda çalışıyor |
| Wi-Fi (NetworkManager + iwd) | Ağlar görünüyor, bağlanırken şifre sorulmuyor: inceleniyor |
| Bluetooth, kulaklık çıkışı, kamera, touchpad | Son ISO'da düzeltmeler var, doğrulanmadı |
| Calamares kurucusu (UEFI GRUB, LUKS2, Windows yanına kurulum) | Kurucu açılıyor; tam kurulum ve kurulu sistemin açılışı doğrulanmadı |
| Paket deposu (`depo.velnoxy.lol`, imzalı) | Canlı; yalnızca `noxos-repos` paketi var |
| KDE Plasma ikincil masaüstü | İlk sürümden sonraya ertelendi |

---

## Özellikler

- **Temel:** LFS 12.4-systemd, Linux 6.16.1 (Intel/AMD dizüstü sürücüleri, Realtek Wi-Fi ve Bluetooth, SOF ses, kamera, I2C-HID dokunmatik yüzey dahil), yalnızca 64-bit (multilib yok).
- **Paket yönetimi:** DNF5 + RPM; `nox install`, `nox remove`, `nox update` birleşik arayüzü. Uygulamalar için Flatpak (Steam yalnızca Flatpak ile).
- **Masaüstü:** Hyprland, Quickshell, Caelestia Shell, Matugen (Material 3 renkleri), Thunar, mpv, Helium tarayıcı (varsayılan), Bibata Modern Classic imleci.
- **Ses ve ağ:** PipeWire + WirePlumber (BlueZ5 ve `alsa-ucm-conf` dahil), NetworkManager (iwd arka ucu), BlueZ.
- **Açılış:** GRUB, Plymouth teması (dönen yörünge, nefes alan yıldız, dalgalı yükleme çubuğu), Caelestia hazır olana kadar ekranı kaplayan Quickshell açılış kaplaması.
- **Zapret2 (DPI aşma):** `nfqws2` + `nft`. Canlı ISO varsayılan olarak `vodafone` presetiyle açılır. Komut: `zapret2 list | set ID | off | status`.
- **Terminal:** kitty, starship, eza, bat, zoxide ve çeyrek-blok karakterlerle çizilmiş, dönen hilal animasyonlu `fastfetch` logosu.
- **Kurucu:** Calamares (UEFI GRUB, LUKS2, ikili önyükleme) ve ilk açılışta `noxos-welcome` sihirbazı.

---

## Canlı ISO girişleri (GRUB)

| Giriş | Ne için |
|---|---|
| **NoxOS Live** | Varsayılan; nouveau kapalı, yazılım çizimi |
| **NVIDIA proprietary driver** | NVIDIA GPU'lu dizüstüler (`noxos.gpu=nvidia`) |
| **All GPU Drivers incl. nouveau** | Deneysel |
| **Plymouth Graphical** | `quiet splash` ile Plymouth açılışı |
| **Verify Media Integrity** | Açılışta medya SHA-256 denetimi |
| **Rescue Mode** | Kurtarma kabuğu |
| **Safe Graphics** | `nomodeset` |

Canlı oturumda kullanıcı `noxos` (parolasız). USB'ye yazarken `iso/live-init.sh` medyayı aday aygıtları deneyerek bulur (hibrit ISO'daki HFS+ bölümü aynı etiketi taşıdığı için etikete güvenilmez).

---

## Mimari

```mermaid
flowchart TD
    HW["Donanım: x86_64, Intel/AMD/NVIDIA GPU, firmware"] --> KI
    KI["Linux 6.16.1 + systemd + PipeWire"] --> PK
    PK["DNF5 / RPM, Flatpak, nox"] --> DE
    DE["Hyprland + Quickshell + Caelestia Shell + Matugen"]
```

Canlı medya Zstandard sıkıştırmalı SquashFS kökünü RAM üzerindeki OverlayFS ile birleştirir. NoxOS'a özel parçalar bu depodadır; paketler sabitlenmiş kaynaklardan (`sources/`) derlenir ve SHA-256 ile doğrulanır.

---

## Dizin yapısı

```text
NoxOS/
├── ROADMAP.md          # Fazlar, kabul ölçütleri ve çalışma günlüğü
├── assets/             # Logo (SVG), açılış animasyonu simülatörü (boot-animation.html)
├── scripts/            # Derleme fazları (00-14), kaynak doğrulama, görsel üreteçleri
├── configs/            # Sistem ve masaüstü yapılandırmaları
│   ├── etc/            # Paket depoları, servisler, zapret2, modprobe, profile.d
│   ├── hyprland/       # hyprland.lua ve tuş atamaları
│   ├── quickshell/     # noxos-splash açılış kaplaması
│   ├── plymouth/       # Plymouth teması (betik + üretilmiş PNG'ler)
│   ├── fastfetch/      # Logo, animasyon kareleri, oynatıcı
│   ├── live/           # Canlı oturum: autologin, kurucu başlatıcı, oturum betiği
│   ├── kernel/         # Çekirdek yapılandırma parçası (donanım desteği)
│   └── caelestia/ kitty/ matugen/ starship/ desktop/
├── installer/          # Calamares modülleri, marka, karşılama sihirbazı
├── packaging/          # nox, RPM spec/depo araçları
├── sources/            # Sabitlenmiş LFS/BLFS kaynak listeleri ve SHA-256'lar
└── iso/                # Canlı init, initramfs, ISO üretimi, QEMU testleri
```

---

## Derleme

Ağır derlemeler WSL2 üzerindeki `NoxOS-LFS` dağıtımında, `/mnt/noxos` derleme kökünde yapılır (en az 12 GB RAM önerilir). CI, Ubuntu 24.04 üzerinde çalışır.

**1. Temel sistem (LFS)**

```bash
sudo bash scripts/check-host-isolated.sh --require-tested-toolchain
sudo bash scripts/01-prepare-env.sh init /mnt/noxos "$(id -un)"
wget --input-file=sources/lfs-12.4-systemd/wget-list --directory-prefix=/mnt/noxos/sources
python3 -B scripts/verify-sources.py --verify-dir /mnt/noxos/sources
bash scripts/01-prepare-env.sh shell /mnt/noxos bash scripts/02-build-toolchain.sh
bash scripts/01-prepare-env.sh shell /mnt/noxos bash scripts/03-build-temporary-tools.sh
sudo bash scripts/04-enter-chroot.sh /mnt/noxos --build-tools
```

Nihai sistem tarifleri `05-prepare-final-system.sh` ile hazırlanır, `04-enter-chroot.sh --build-final` ile derlenir. Çekirdek: `scripts/06-build-kernel.sh ARŞİV ÇIKTI --install-modules KÖK` (yapılandırma parçasındaki her `CONFIG_` satırının çekirdeğe girdiğini doğrular).

**2. Paketler (BLFS ve masaüstü)**

`10-build-phase5.sh` (ağ, ses, ikincil araçlar), `11-build-phase6.sh` (RPM ve DNF5 zinciri), `13-build-phase7.sh` (masaüstü: Mesa, Qt6, Hyprland, Quickshell, Caelestia, uygulamalar). Her aşama `.done` işaretiyle atlanabilir, kaldığı yerden devam eder. `sources/noxos-blfs-manifest.json` her paketin sürümünü ve SHA-256'sını tutar.

**3. NVIDIA (isteğe bağlı)**

```bash
bash scripts/07-build-nvidia.sh   # resmi .run, açık modüller, SHA-256 doğrulamalı
```

**4. Canlı ISO**

```bash
NOXOS_NVIDIA_STAGE=/yol/stage \
  sudo bash iso/build-live-desktop-iso.sh /mnt/noxos VMLINUZ SÜRÜM MODÜL_KÖKÜ ÇIKTI_DİZİNİ
```

İsteğe bağlı: `NOXOS_ZAPRET2_PRESET=ID|none` (varsayılan `vodafone`). Çıktı `noxos-live-desktop.iso`, birim adı `NOXOS_LIVE`.

---

## Test

`iso/boot-live-desktop.sh ISO ÇIKTI [bios|uefi] [SANİYE]` ISO'yu QEMU'da açar; zaman çizelgesine göre ekran görüntüsü, tuş ve metin gönderir (`NOXOS_TIMELINE`). `NOXOS_KERNEL`, `NOXOS_INITRD` ve `NOXOS_APPEND` ile belirli bir komut satırı doğrudan denenebilir. Kurulum ve servis testleri `iso/test-*.sh` altındadır, birim testleri `scripts/test_*.py` ve `installer/test_installer.py` içindedir.

**KVM (WSL2):** WSL çekirdeğinde KVM modülleri vardır ama yüklü gelmez. `irqbypass`, `kvm`, `kvm-intel` modülleri sırayla yüklenirse `/dev/kvm` oluşur ve QEMU testleri saniyeler sürer. Aksi halde TCG ile dakikalar sürer.

**USB'ye yazma:** ISO hibrit GPT düzenlidir, doğrudan ham yazılır (Ventoy bu initramfs ile çalışmadı). Yazmadan önce hedef diski ve yazdıktan sonra SHA-256'yı doğrulayın.

---

## Paket deposu

İstemci yapılandırması `configs/etc/yum.repos.d/noxos.repo` içindedir: `core`, `desktop` ve `apps` depoları `https://depo.velnoxy.lol/rolling/x86_64/` altında, `gpgcheck=1` ve `repo_gpgcheck=1` açık. İmzalama anahtarı `NoxOS Package Signing <depo@velnoxy.lol>`, genel anahtar `configs/etc/pki/rpm-gpg/RPM-GPG-KEY-noxos`. Yayın hattı `.github/workflows/publish-repo.yml` ile RPM'leri imzalar, indeksler ve Cloudflare R2'ye yükler.

---

## Açık işler

- Wi-Fi bağlanırken şifre istemi; Bluetooth, ses ve kamera doğrulaması.
- Calamares ile tam kurulum, kurulu sistemin açılışı, `os-prober` (GRUB'da Windows).
- Normal girişte GPU'nun otomatik seçimi.
- Caelestia eksik araçları: `app2unit`, `cliphist`, `playerctl`, `gpu-screen-recorder`; Neovim ve Yazi (Rust araç zinciri).
- Helium indirmesi için yayıncı GPG imza doğrulaması.
- Depoya gerçek paketlerin konması.

Ayrıntılar ve kanıtlar için [ROADMAP.md](ROADMAP.md).
