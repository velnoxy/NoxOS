# NoxOS

<p align="center">
  <img src="assets/logo/noxos-logo-horizontal-transparent.svg" alt="NoxOS" width="320" />
</p>

NoxOS, **Linux From Scratch 12.4-systemd** tabanlı bağımsız bir x86_64 dağıtım projesidir. Aşağıdaki mimari, **DNF5 / RPM**, **Flatpak** ve canlı masaüstü için geliştirme hedeflerini tanımlar. Doğrulanmış aşamalar [yol haritasında](ROADMAP.md) kayıtlıdır.

Birincil masaüstü hedefi, Wayland üzerinde Hyprland, Caelestia Shell, Quickshell ve Matugen bileşenlerini birleştirir.

---

## Hedef mimari

- Temel sistem LFS 12.4-systemd kaynaklarından derlenir.
- Dağıtım paketlerinin sahipliği RPMDB'de tutulur; kullanıcı arayüzü `nox` (`nox install`, `nox remove`, `nox update`) doğrudan **DNF5** üzerinden çalışır.
- Uygulamalar için Flatpak ve Flathub hedeflenir. Uygulama, 32-bit çalışma zamanı ve GPU desteği ayrı test edilir.
- Birincil profil Hyprland ve Caelestia Shell kullanır. İkincil profil KDE Plasma 6 kullanır.
- Canlı medya Zstandard sıkıştırmalı SquashFS kökünü RAM üzerindeki OverlayFS ile birleştirir. BIOS ve UEFI açılışı test ISO'sunda QEMU ile doğrulandı. NoxOS dağıtım imajı yol haritasındaki kabul aşamalarına bağlıdır.

---

## 🏗️ Sistem Mimarisi

```mermaid
flowchart TD
    subgraph Hardware ["Donanım Katmanı"]
        CPU["x86_64 CPU (Intel / AMD Microcode)"]
        GPU["GPU (Intel / AMD / Nvidia DRM KMS)"]
        Firmware["Firmware (/lib/firmware)"]
    end

    subgraph KernelInit ["Çekirdek & Başlatma"]
        LinuxKernel["Linux Kernel 6.x (OverlayFS, Cgroups v2)"]
        SystemdInit["Systemd (Logind, Timesyncd NTP, Resolved DNS)"]
        PipeWire["PipeWire + WirePlumber"]
    end

    subgraph Packaging ["Paket & Uygulama Katmanı"]
        DNF5["DNF5 (RPM Engine, libsolv)"]
        Flatpak["Flatpak (Flathub Sandbox - Steam / Discord / 32-bit)"]
    end

    subgraph Desktops ["Masaüstü Katmanı"]
        subgraph CaelestiaDesktop ["NoxOS Caelestia Edition (Birincil)"]
            Hyprland["Hyprland (C++23 Wayland Compositor)"]
            Quickshell["Quickshell Engine (Qt6 QML)"]
            CaelestiaShell["Caelestia Shell (Bar, Control Center, OSD)"]
            Matugen["Matugen (Dynamic Material 3 Colors)"]
        end

        subgraph PlasmaDesktop ["NoxOS Plasma Edition (İkincil)"]
            KWin["KWin Wayland"]
            Plasma6["KDE Plasma 6 Workspace"]
        end
    end

    Hardware --> KernelInit
    KernelInit --> Packaging
    Packaging --> Desktops
```

---

## 📂 Proje Dizin Yapısı

```text
NoxOS/
├── ROADMAP.md          # Faz 0-9, kabul ölçütleri ve çalışma günlüğü
├── README.md           # Proje tanıtımı ve mimari dokümantasyonu
├── assets/             # NoxOS görselleri ve boot önizlemesi
├── scripts/            # Konak, derleme, kaynak doğrulama ve chroot betikleri
├── configs/            # Sistem, donanım ve arayüz ayarları
│   ├── caelestia/      # Oturum ve renk betikleri
│   ├── desktop/        # Kurulu sistem masaüstü ve ilk açılış girişleri
│   ├── etc/            # Paket depoları, servisler, donanım, SDDM ve RPM makroları
│   ├── fastfetch/      # Sistem bilgisi ayarları ve NoxOS ASCII logosu
│   ├── hyprland/       # Hyprland ayarları ve tuş atamaları
│   ├── kernel/         # Canlı açılış kernel yapılandırma parçaları
│   ├── kitty/          # Terminal varsayılan ayarları ve renk şablonu
│   ├── live/           # Canlı oturum kurucu başlatıcısı, SDDM autologin ve girişler
│   ├── matugen/        # Material 3 dinamik renk şablonları ve çıktı eşlemesi
│   ├── plymouth/       # Plymouth boot tema varlıkları
│   └── starship/       # Kabuk istemi ayarları
├── installer/          # Kurucu önizleme, Calamares modülleri ve karşılama sihirbazı
├── packaging/          # `nox` birleşik paket yöneticisi (DNF5, .deb, AUR, Flatpak, AppImage) ve RPM spec/repo araçları
├── sources/            # Sabitlenmiş LFS kaynak listesi ve sağlama toplamları
└── iso/                # Canlı init, ISO üretimi ve sanal makine testleri
```

---

## Derleme ortamı

CI, Ubuntu 24.04 üzerinde LFS 12.4-systemd'nin test edilmiş Binutils ve GCC sınırlarını uygular. Ubuntu WSL'de yerel araçları kontrol etmek için geçici bir mount namespace kullanan betiği çalıştırın. Binutils 2.45'i aşan bir konakta `--require-tested-toolchain` ile kontrol başarısız olur.

```bash
sudo bash scripts/check-host-isolated.sh --require-tested-toolchain
sudo bash scripts/01-prepare-env.sh init /mnt/noxos "$(id -un)"
bash scripts/01-prepare-env.sh shell /mnt/noxos
```

`/mnt/noxos` için Linux dosya sistemi üzerinde boş bir dizin kullanın. `shell` derleme kullanıcısı olarak temiz bir ortam başlatır. Host kontrolündeki geçici Bash bağlantısı, kontrol süreciyle birlikte kapanır. Çapraz derleme için LFS gereksinimlerini karşılayan ayrı Linux ortamı gerekir.

`sources/lfs-12.4-systemd/` dizinindeki adresler ve MD5 kayıtları [LFS 12.4-systemd kaynak listesinden](https://www.linuxfromscratch.org/lfs/view/12.4-systemd/chapter03/introduction.html) alınmıştır. İlk çapraz derlemenin sekiz girdisi ayrıca SHA-256 ile doğrulanır. Diğer MD5 kayıtları upstream dosya eşleşmesini kontrol eder.

```bash
wget --input-file=sources/lfs-12.4-systemd/wget-list --directory-prefix=/mnt/noxos/sources
python3 -B scripts/verify-sources.py --verify-dir /mnt/noxos/sources
```

Yalnızca `toolchain-order.txt` içindeki girdiler indirildiyse doğrulamaya `--toolchain-only` ekleyin.

Hazırlanmış derleme kökünde çapraz araçları oluşturmak ve sonuçlarını yeniden doğrulamak için:

```bash
bash scripts/01-prepare-env.sh shell /mnt/noxos bash scripts/02-build-toolchain.sh
bash scripts/01-prepare-env.sh shell /mnt/noxos bash scripts/02-build-toolchain.sh --verify
```

Betik, LFS Bölüm 5 sırasıyla Binutils, GCC, Linux API başlıkları, Glibc ve Libstdc++ aşamalarını çalıştırır. Günlükler ve tamamlanan aşamaların kayıtları `/mnt/noxos/sources/.toolchain` altında tutulur. Aynı komut, tamamlanan aşamaları kontrol edip sonraki aşamadan devam eder. `--verify` örnek C ve C++ programları için hedef yükleyiciyi ve kitaplıkları sınar.

Çapraz araçlar doğrulandıktan sonra Bölüm 6 ve Bölüm 7 geçici araçları sırasıyla şu komutlarla derlenir:

```bash
bash scripts/01-prepare-env.sh shell /mnt/noxos bash scripts/03-build-temporary-tools.sh
sudo bash scripts/04-enter-chroot.sh /mnt/noxos --build-tools
```

İkinci komut yalnızca yalıtılmış derleme ortamında çalıştırılır. Chroot için ayrı PID ve mount namespace açar. `/dev` ve `/run` ayrı tmpfs üzerinde oluşturulur. Derleyici, hedef sistemin `/usr` içindeki araçlarıyla sınanır.

Nihai temel sistem tarifleri, `05-prepare-final-system.sh` içindeki sabit LFS `r12.4` ve jhalfs commit'lerinden çıkarılır. Girdi olarak derleme kullanıcısına ait iki temiz Git çalışma kopyası kullanılır. Hostta `git`, `xsltproc`, `xmllint`, `docbook-xml` ve `docbook-xsl` gerekir. Bölüm 8’in kritik test günlükleri `/mnt/noxos/sources/.final-system` altında paket başına saklanır.

```bash
bash scripts/05-prepare-final-system.sh LFS_KİTABI JHALFS /home/noxos/lfs-12.4-final-recipes
sudo bash scripts/04-enter-chroot.sh /mnt/noxos --build-final /home/noxos/lfs-12.4-final-recipes
bash scripts/06-build-kernel.sh /mnt/noxos/sources/linux-6.16.1.tar.xz /home/noxos/kernel-6.16.1
```

## Canlı ISO

`iso/build-iso.sh`, hazır bir NoxOS kök dizinini veya SquashFS imajını, x86_64 çekirdeğini ve eşleşen initramfs'i birleştirir. Initramfs, `iso/live-init.sh` dosyasını `/init` olarak içermeli ve kullandığı komutları, dosya sistemlerini ve medya sürücülerini sağlamalıdır. ISO üretimi için iki GRUB platformu, `xorriso`, `mtools` ve SquashFS araçları gerekir.

NoxOS temel sistemi için tüm paketler doğrulandıktan sonra `07-stage-live-rootfs.sh` ile canlı kök hazırlanır. `iso/build-initramfs.sh` hedefin kendi çalıştırılabilir dosyalarını ve dinamik kitaplıklarını paketler. `iso/test-systemd-boot.sh` BIOS ve UEFI altında gerçek NoxOS çekirdeğinden systemd'ye geçişi, yazılabilir canlı kökü ve oturum başına makine kimliğini sınar.

```bash
sudo bash scripts/07-stage-live-rootfs.sh /mnt/noxos /home/noxos/live-rootfs
sudo bash iso/test-systemd-boot.sh /home/noxos/live-rootfs \
  /home/noxos/kernel-6.16.1/vmlinuz-6.16.1-noxos 6.16.1-noxos /home/noxos/live-verification/systemd
```

```bash
bash iso/build-iso.sh ROOTFS VMLINUZ INITRAMFS out/NoxOS-x86_64.iso
(cd out && sha256sum -c NoxOS-x86_64.iso.sha256)
```

GitHub Actions, test kökünü BIOS ve UEFI altında QEMU'da açar. NoxOS girdilerini paketlemek için aynı depodaki bir çalıştırmaya `vmlinuz`, `initramfs.img` ve `filesystem.squashfs` dosyalarını içeren `noxos-live-inputs` artifact'ı ekleyin ve `workflow_dispatch` ile bu çalıştırmanın `build_run_id` değerini verin. NoxOS kök sistemi ve çekirdeğinin kaynaklardan üretilmesi yol haritasında açık işlerdir.
