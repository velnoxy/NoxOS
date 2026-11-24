# NoxOS: Bağımsız Linux İşletim Sistemi Geliştirme Yol Haritası (Revize v4.0 - Master Release)

**Proje Adı:** NoxOS  
**Mimari:** `x86_64` (Saf 64-bit LFS 12.x Temeli + Enterprise-grade DNF5/RPM)  
**Paket Yöneticisi:** **DNF5** (Modern C++ motoru, `libsolv` SAT çözücü, `.rpm` formatı, GPG imza doğrulaması)  
**Uygulama & 32-Bit Uyumluluk:** **Flatpak** (`flathub` entegrasyonu ile Steam, Discord, Spotify, Wine)  
**Grafik Uygulama Mağazası:** **KDE Discover** (Kirigami / Qt6 tabanlı, Material 3 kart görünümü, Flathub + DNF birleşik desteği)  
**Birincil Masaüstü:** **Hyprland + Caelestia Shell** (Quickshell / Qt6 QML / Matugen M3 / SWWW / OSD / Scratchpad / Pano)  
**İkincil Masaüstü:** **KDE Plasma 6** (Qt6 ve KF6 ekosistemi)  
**Grafik Yığını:** Wayland Native (Mesa / Vulkan / PipeWire / WirePlumber)  
**Donanım & Firmware:** `linux-firmware` + CPU Mikrokod (Intel/AMD) + Hibrit NVIDIA sürücüleri  
**Init & Sistem Servisleri:** `systemd` (Logind, Udev, Timesyncd, Resolved, ZRAM Swap, Firewalld, CUPS)  
**Terminal & Kabuk:** `Kitty` + `Starship` (Material Prompt) + `Fastfetch` (NoxOS ASCII) + `eza` + `bat` + `zoxide`  
**Canlı Sistem (Live ISO):** OverlayFS + SquashFS (Zstd) + Hibrit UEFI/BIOS El-Torito Önyükleyici  
**Otomasyon & CI/CD:** GitHub Actions tabanlı otomatik ISO ve paket derleme hattı  

---

## Faz 1: Host Geliştirme Ortamı ve İzolasyon

* [x] **Host Doğrulama:** `scripts/00-check-host.sh` ile LFS 12.x derleme gereksinimleri kontrolü.
* [ ] **İzole Derleme Ortamı:**
  * [ ] WSL2 (ext4 sanal diski), Linux VM veya GitHub Actions CI/CD ortamı.
  * [ ] Sınırlı yetkili `noxos` kullanıcısı, izole `.bashrc` ve temiz `PATH` ortamı.
  * [ ] `$NOXOS` (`/mnt/noxos`), `$NOXOS/sources` ve `$NOXOS/tools` dizinlerinin hazırlanması.
  * [ ] `NOXOS_TGT=x86_64-noxos-linux-gnu`, `LC_ALL=POSIX`, `MAKEFLAGS="-j$(nproc)"`.

## Faz 2: Cross-Toolchain (Çapraz Derleme Araçları)

* [ ] **Binutils (Pass 1):** Çapraz assembler ve bağlayıcı.
* [ ] **GCC (Pass 1):** Statik C çapraz derleyicisi.
* [ ] **Linux API Headers:** 6.x çekirdek başlık dosyaları (`/usr/include`).
* [ ] **Glibc:** Standart C kütüphanesi, yerel ayarlar ve dinamik bağlayıcı.
* [ ] **Libstdc++ (Pass 1):** C++ standart kütüphanesi.

## Faz 3: Geçici Araçlar ve Chroot İzolasyonu

* [ ] **Geçici Çapraz Araçlar:** `M4`, `Ncurses`, `Bash`, `Coreutils`, `Diffutils`, `File`, `Findutils`, `Gawk`, `Grep`, `Gzip`, `Make`, `Patch`, `Sed`, `Tar`, `Xz`, `Binutils (Pass 2)`, `GCC (Pass 2)`.
* [ ] **Sanal Çekirdek Dosya Sistemleri:** `$NOXOS/{dev,proc,sys,run}` dizinlerinin `bind` montajı.
* [ ] **Chroot Ortamına Geçiş:** Saf hedef sistem hiyerarşisine giriş.
* [ ] **FHS ve Temel Dosyalar:** `/bin`, `/sbin`, `/usr`, `/var`, `/etc`, `/root`, `/home` dizinleri.

## Faz 4: Nihai Temel Sistem Paketleri

* [ ] **Kalıcı Toolchain:** `Binutils (Final)`, `GMP`, `MPFR`, `MPC`, `GCC (Final C/C++)`, `Glibc (Final)`.
* [ ] **Güvenlik ve Kimlik:** `Shadow` (Kullanıcı hesapları, parola şifreleme), `Sudo` (Yetki yükseltme).
* [ ] **Ağ & SSL:** `OpenSSL`, `CA-Certificates`, `Curl`, `Wget`, `Git`.
* [ ] **Temel Sistem Araçları:** `Coreutils`, `Diffutils`, `Findutils`, `Gawk`, `Grep`, `Gzip`, `IPRoute2`, `Kmod`, `Make`, `Patch`, `Tar`, `Util-linux`, `E2fsprogs`, `Procps-ng`, `Vim`.

## Faz 5: Init, Çekirdek, Donanım ve Sistem Servisleri

* [ ] **Init Sistemi & Servisler (Systemd):**
  * [ ] `systemd` (Logind, Udev, Journald).
  * [ ] `systemd-timesyncd` (NTP saat senkronizasyonu - SSL hatalarını önler).
  * [ ] `systemd-resolved` (Dinamik DNS çözümleyici).
  * [ ] `zram-generator` (Sıkıştırılmış Zstd ZRAM takas alanı - OOM donmalarını engeller).
  * [ ] `D-Bus` & `Polkit` (Yetkilendirme motoru).
  * [ ] `firewalld` (Ağ güvenliği ve port koruması).
  * [ ] `CUPS` & `SANE` (Yazıcı ve tarayıcı servisleri).
* [ ] **Dosya Sistemi Birlikte Çalışabilirlik (Interoperability):**
  * [ ] `ntfs-3g` / `ntfs3` (Windows diskleri okuma/yazma).
  * [ ] `exfatprogs` & `dosfstools` (Flash bellek ve SD kart formatları).
  * [ ] `udisks2` + `Tumbler` (Otomatik USB algılama ve dosya önizlemeleri).
* [ ] **Donanım, Güç ve Laptop Yönetimi:**
  * [ ] `UPower` (Caelestia Shell batarya göstergesi için D-Bus servisi).
  * [ ] `Brightnessctl` (Ekran parlaklığı kontrolü).
  * [ ] `power-profiles-daemon` (Güç tasarrufu / performans profilleri).
  * [ ] `systemd-logind` Lid Switch yapılandırması (Kapak kapandığında askıya alma).
* [ ] **Donanım Firmware & Çekirdek (Linux Kernel 6.x):**
  * [ ] **CPU Mikrokod:** `intel-microcode` ve `amd-ucode` (Initramfs içine gömülü).
  * [ ] **linux-firmware:** Wi-Fi (AX200/210, Realtek, Broadcom), Bluetooth ve GPU firmware'leri (`/lib/firmware`).
  * [ ] **NVIDIA Hibrit Desteği:** `nvidia-open` / tescilli sürücü entegrasyonu, `nvidia-drm.modeset=1` ve Wayland ortam değişkenleri.
  * [ ] **Çekirdek Gömülü Modülleri (`=y`):** `CONFIG_OVERLAY_FS`, `CONFIG_SQUASHFS`, `CONFIG_ISO9660_FS`, `CONFIG_LOOP`, `CONFIG_CGROUPS`, `CONFIG_DEVTMPFS`.
* [ ] **Ses ve Ağ:**
  * [ ] `NetworkManager` + `iwd` + `NetworkManager-wireguard` / `openvpn`.
  * [ ] `PipeWire` + `WirePlumber` (Oturum yöneticisi) + `pavucontrol`.

## Faz 6: Modern Paket Yöneticisi (DNF5 / RPM) & Flatpak

* [ ] **RPM Altyapısı:** `rpm` paket motoru (spec derleyici, SQLite / NDB veritabanı).
* [ ] **DNF5 Motoru (C++):**
  * [ ] `libsolv` (Ultra hızlı SAT bağımlılık çözücüsü).
  * [ ] `librepo` (GPG anahtar doğrulamalı HTTPS uzak repo istemcisi).
  * [ ] `dnf5` CLI (`dnf5 install`, `dnf5 remove`, `dnf5 update`, `dnf5 repoquery`).
* [ ] **NoxOS Uzak Depo Yapılandırması:**
  * [ ] `/etc/dnf/dnf.conf` ve `/etc/yum.repos.d/noxos.repo`.
  * [ ] GPG anahtarı ile imzalanmış repomd meta verileri.
* [ ] **Flatpak & Flathub Entegrasyonu (Steam / Discord / 32-Bit Çözümü):**
  * [ ] `flatpak` + `bubblewrap` (Sandbox) + `ostree`.
  * [ ] Varsayılan Flathub deposunun otomatik bağlanması (`flathub.flatpakrepo`).

## Faz 7: Grafik Altyapı, Caelestia Shell (Hyprland) ve KDE Plasma

* [ ] **Gelişmiş Toolchain:** `LLVM` / `Clang`, `Rustc` + `Cargo`, `Python3`, `Meson`, `Ninja`, `CMake`.
* [ ] **Temel Grafik Katmanı (Wayland):**
  * [ ] `Wayland`, `Wayland-Protocols`, `libinput`, `seatd`, `xwayland`, `pixman`.
  * [ ] `Mesa` (OpenGL ve Vulkan - Radv, Anv, Zink, NVK).
  * [ ] `Fontconfig`, `Freetype`, **Material Symbols**, **JetBrains Mono Nerd Font**, **Inter**.
* [ ] **Qt6 Ekosistemi (Ortak Motor):**
  * [ ] `qt6-base`, `qt6-declarative` (QML), `qt6-wayland`, `qt6-svg`, `qt6-shadertools`.
* [ ] **Birincil Ortam — Hyprland + Caelestia Shell:**
  * [ ] `Hyprland` + `hyprutils` + `aquamarine` + `hyprlang` + `hyprcursor`.
  * [ ] **Quickshell:** C++ & Qt6/QML tabanlı fluid masaüstü motoru.
  * [ ] **Caelestia Shell (`caelestia-shell`):** Bütünleşik hap bar, morphing kontrol merkezi, ses/ışık kaydırıcıları, hava durumu, medya çalar.
  * [ ] **Matugen:** Duvar kağıdından anlık Material 3 renk paleti üreten Rust aracı.
  * [ ] **SWWW:** GPU destekli pürüzsüz dalgalı duvar kağıdı motoru.
  * [ ] **Caelestia Ekosistemi:** `playerctl`, `socat`, `jq`, `cliphist` (Super+V), duvar kağıdı değiştirici (Super+W), güç menüsü (Super+X), scratchpad (Super+S).
  * [ ] **Terminal UX:** `Kitty` + `Starship` Material You Prompt + `Fastfetch` NoxOS ASCII + `eza` + `bat` + `zoxide`.
  * [ ] **Klasik Uygulamalar:** `Thunar`, `Yazi`, `Neovim`, `Grim` + `Slurp` + `Swappy`, `MPV`, `Hyprlock`.
  * [ ] `xdg-desktop-portal` + `xdg-desktop-portal-hyprland`.
* [ ] **Grafik Uygulama Mağazası:**
  * [ ] **KDE Discover (`plasma-discover`):** Kirigami Qt6 tabanlı, Material 3 kart stili, Flathub + DNF5 birleşik desteği.
* [ ] **İkincil Ortam — KDE Plasma 6:**
  * [ ] `KDE Frameworks 6 (KF6)` + `Plasma Desktop` (KWin, Dolphin, Kate, Konsole).
  * [ ] `xdg-desktop-portal-kde`.
* [ ] **Giriş Yöneticisi (Display Manager):**
  * [ ] `SDDM` (Wayland modunda, Caelestia / Material You temalı).

## Faz 8: Kurulum Sihirbazı (Installer) ve Canlı İmaj (Live ISO)

* [ ] **Canlı Sistem (Live Initramfs) Mimarisi:**
  * [ ] CPU mikrokod entegrasyonu (erken önyükleme katmanı).
  * [ ] USB/CD cihazını etiketle (`LABEL=NOXOS_LIVE`) bulma.
  * [ ] `filesystem.squashfs` dosyasının `loop` üzerinden bağlanması.
  * [ ] RAM üzerinde `tmpfs` + `overlayfs` montajı.
  * [ ] `switch_root` ile canlı ortama geçiş ve SDDM canlı kullanıcı (`noxos`) oturumu.
* [ ] **Modüler NoxOS Installer (`installer/noxos-installer.py`):**
  * [ ] Disk bölümleme (GPT, ESP FAT32 + root ext4/btrfs).
  * [ ] Masaüstü Seçimi: Caelestia Edition (Varsayılan) vs Plasma Edition.
  * [ ] DNF5 ve Flatpak hazır paket önbelleğinin kopyalanması.
  * [ ] Kullanıcı oluşturma, root parolası, saat dilimi ve GRUB UEFI kurulumu.
* [ ] **NoxOS Welcome Uygulaması (`installer/noxos-welcome.py`):**
  * [ ] İlk açılışta güncelleme kontrolü, tek tıkla Flathub yazılım kurulumu ve kısayol rehberi.
* [ ] **Önyüklenebilir ISO Üretimi:**
  * [ ] `mksquashfs` ile kök sistemin sıkıştırılması (`zstd` algoritması ile).
  * [ ] GRUB EFI (`bootx64.efi` + `efiboot.img`) ve BIOS MBR hibrit önyükleme yapılandırması.
  * [ ] `xorriso` ile `NoxOS-1.0-x86_64.iso` imajının paketlenmesi.
* [ ] **CI/CD Pipeline (`.github/workflows/build-iso.yml`):**
  * [ ] GitHub Actions üzerinde otomatik doğrulama, derleme ve ISO üretimi.
