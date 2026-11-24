# NoxOS: Sıfırdan Linux İşletim Sistemi Geliştirme Yol Haritası (Revize v2.0)

**Proje Adı:** NoxOS  
**Hedef Mimari:** `x86_64` (Linux From Scratch 12.x & BLFS Standartları)  
**Birincil Masaüstü:** **Hyprland + Caelestia Shell** (Quickshell / Qt6 QML / Matugen - Material You)  
**İkincil Masaüstü:** **KDE Plasma 6** (Tam donanımlı klasik Qt6 masaüstü)  
**Grafik Yığını:** Wayland Native (Mesa / Vulkan / PipeWire / WirePlumber)  
**Paket Yöneticisi:** `noxpkg` (Özgün `.nox` formatı: zstd + metadata + bağımlılık çözücü + hook motoru)  
**Init Sistemi:** `systemd` (Entegre logind, udev, networkd/resolved)  
**Canlı Sistem (Live ISO):** OverlayFS + SquashFS + Hibrit UEFI/BIOS El-Torito Önyükleyici  

---

## Faz 1: Host Geliştirme Ortamı ve İzolasyon

* [ ] **İzole Derleme Ortamı:**
  * [ ] WSL2 (Saf ext4 sanal diski) veya QEMU/Debian tabanlı Linux host ortamı.
  * [ ] Host araçlarının sürümlerinin doğrulanması (`00-check-host.sh`).
* [ ] **Kullanıcı ve İzin İzolasyonu:**
  * [ ] Sınırlı yetkili `noxos` derleme kullanıcısının ve grubunun oluşturulması.
  * [ ] Temiz derleme ortamı (`/home/noxos/.bashrc` ve `/home/noxos/.bash_profile` - boş `PATH`, `LC_ALL=POSIX`).
* [ ] **Hedef Dizin ve Kaynak Havuzu:**
  * [ ] `$NOXOS` (`/mnt/noxos`) hedef dizini ve `$NOXOS/sources` kaynak dizininin hazırlanması.
  * [ ] Çevre değişkenleri: `NOXOS_TGT=x86_64-noxos-linux-gnu`, `MAKEFLAGS="-j$(nproc)"`.
  * [ ] Kaynak paketlerin (`.tar.xz`, `.tar.gz`) ve upstream LFS yamalarının indirilip SHA256 doğrulamalarının yapılması.

## Faz 2: Cross-Toolchain (Çapraz Derleme Araçları)

Host sistem kütüphanelerine bağımlılığı kesmek için ara çapraz derleyicinin üretilmesi:

* [ ] **Binutils (Pass 1):** Çapraz assembler (`as`) ve linker (`ld`).
* [ ] **GCC (Pass 1):** Statik C çapraz derleyicisi (libgcc ile).
* [ ] **Linux API Headers:** 6.x çekirdek başlık dosyalarının `/usr/include` altına kurulması.
* [ ] **Glibc:** Standart C kütüphanesi, yerel ayarlar (locales) ve dinamik bağlayıcı (`ld-linux-x86-64.so.2`).
* [ ] **Libstdc++ (Pass 1):** C++ standart kütüphanesinin derlenmesi.

## Faz 3: Geçici Araçlar ve Chroot İzolasyonu

* [ ] **Ara Araçların Çapraz Derlenmesi:**
  * [ ] `M4`, `Ncurses`, `Bash`, `Coreutils`, `Diffutils`, `File`, `Findutils`, `Gawk`, `Grep`, `Gzip`, `Make`, `Patch`, `Sed`, `Tar`, `Xz`, `Binutils (Pass 2)`, `GCC (Pass 2)`.
* [ ] **Sanal Çekirdek Dosya Sistemlerinin Bağlanması:**
  * [ ] `$NOXOS/dev`, `$NOXOS/proc`, `$NOXOS/sys`, `$NOXOS/run` dizinlerinin `bind` ile bağlanması.
* [ ] **Chroot Geçişi:**
  * [ ] `chroot "$NOXOS" /usr/bin/env -i ... /bin/bash --login` ile saf hedef sisteme giriş.
* [ ] **FHS ve Temel Dosyalar:**
  * [ ] Standart Linux dizin ağacı: `/bin`, `/sbin`, `/usr/{bin,sbin,lib,include,src}`, `/var/{log,lib,run,cache}`, `/etc`, `/root`, `/home`.
  * [ ] Temel sistem dosyaları: `/etc/passwd`, `/etc/group`, `/etc/hosts`, `/etc/fstab`.

## Faz 4: Nihai Temel Sistem Paketleri (Final LFS)

* [ ] **Kalıcı Toolchain ve Kütüphaneler:**
  * [ ] `Man-pages`, `Iana-Etc`, `Glibc (Final)`, `Zlib`, `Bzip2`, `Xz`, `Zstd`, `File`, `Readline`, `M4`, `Bc`, `Flex`, `Tcl`, `Expect`, `DejaGNU`.
  * [ ] `Binutils (Final)`, `GMP`, `MPFR`, `MPC`, `GCC (Final C/C++)`.
* [ ] **Güvenlik, Kimlik ve Sistem Yönetimi:**
  * [ ] `Shadow` (Kullanıcı hesapları, parola şifreleme).
  * [ ] `Sudo` / `Doas` (Yetki yükseltme yönetimi - Wayland sıradan kullanıcı zorunluluğu).
  * [ ] `OpenSSL` ve `CA-Certificates` (Güvenli HTTPS bağlantıları).
  * [ ] `Pkgconf`, `Ncurses`, `Sed`, `Psmisc`, `Gettext`, `Bison`, `Grep`, `Bash`, `Libtool`, `GDBM`, `Gperf`, `Expat`, `Inetutils`, `Perl`, `XML::Parser`, `Intltool`, `Autoconf`, `Automake`.
  * [ ] `Kmod`, `Coreutils`, `Diffutils`, `Gawk`, `Findutils`, `Groff`, `GRUB (BIOS + EFI)`, `Gzip`, `IPRoute2`, `Kbd`, `Libpipeline`, `Make`, `Patch`, `Tar`, `Texinfo`, `Vim`, `Procps-ng`, `Util-linux`, `E2fsprogs`.
  * [ ] `Curl`, `Wget`, `Git` (Ağ ve paket indirme altyapısı).

## Faz 5: Init Sistemi (Systemd), Çekirdek (Kernel) ve Temel Servisler

* [ ] **Systemd Entegrasyonu:**
  * [ ] `Systemd` (Journald, Logind, Udev, Networkd, Resolved, Timedated).
  * [ ] `D-Bus` (Oturum ve sistem veri yolu).
  * [ ] `Polkit` (PolicyKit - Arayüz ve donanım yetkilendirme motoru).
* [ ] **Çekirdek Derleme (Linux Kernel 6.x):**
  * [ ] Systemd gereksinimleri: `CONFIG_CGROUPS`, `CONFIG_DEVTMPFS`, `CONFIG_SECCOMP`, `CONFIG_AUTOFS4_FS`.
  * [ ] Live ISO gereksinimleri (Built-in `=y`): `CONFIG_OVERLAY_FS`, `CONFIG_SQUASHFS`, `CONFIG_ISO9660_FS`, `CONFIG_LOOP`.
  * [ ] Grafik ve donanım: DRM/KMS (Intel `i915/xe`, AMD `amdgpu/radeon`, Nouveau/Nvidia), Bluetooth, Wi-Fi firmware (`linux-firmware`).
* [ ] **Ağ ve Ses Katmanı:**
  * [ ] `NetworkManager` + `iwd` / `wpa_supplicant`.
  * [ ] `PipeWire` + `WirePlumber` (Oturum yöneticisi) + `ALSA-plugins` + `pavucontrol`.

## Faz 6: Özgün Paket Yöneticisi (`noxpkg`)

* [ ] **Paket Formatı Şartnamesi (`.nox`):**
  * [ ] `metadata.json` (Ad, sürüm, açıklama, lisans, bağımlılıklar, çakışmalar).
  * [ ] `data.tar.zst` (Kök dosya sistemi yapısındaki ikili dosyalar).
  * [ ] `hooks.json` / `install.sh` (Pre-install, post-install, pre-remove, post-remove tetikleyicileri).
* [ ] **Paket Yöneticisi Çekirdeği (`noxpkg` CLI):**
  * [ ] `noxpkg install <paket>` / `noxpkg remove <paket>`
  * [ ] `noxpkg group-install <grup>` (Örn: `desktop-hyprland`, `desktop-plasma`)
  * [ ] `noxpkg query` / `noxpkg info` / `noxpkg list`
* [ ] **Hook & Tetikleyici Mekanizması:**
  * [ ] Otomatik `ldconfig` çalıştırılması.
  * [ ] `update-desktop-database` ve `update-mime-database`.
  * [ ] `glib-compile-schemas`.
  * [ ] `systemd-sysusers` / `systemd-tmpfiles`.
* [ ] **Paket İnşa Motoru (`nox-build`):**
  * [ ] `Noxfile` / `recipe.yaml` tariflerinden otomatik derleme ve `.nox` paketi oluşturma aracı.

## Faz 7: Grafik Altyapı, Caelestia Shell (Hyprland) ve KDE Plasma

* [ ] **Gelişmiş Toolchain (BLFS Temeli):**
  * [ ] `LLVM` / `Clang` (Mesa ve derlemeler için).
  * [ ] `Rust` (`rustc` + `cargo`) (Matugen ve modern bileşenler için).
  * [ ] `Python3` + `Meson` + `Ninja` + `CMake`.
* [ ] **Temel Grafik Katmanı (Wayland):**
  * [ ] `Wayland` + `Wayland-Protocols` + `libinput` + `seatd` + `xwayland` + `pixman`.
  * [ ] `Mesa` (OpenGL, Vulkan - Radv, Anv, Zink).
  * [ ] `Fontconfig` + `Freetype` + `JetBrains Mono Nerd Font` + `Inter` / `Roboto`.
* [ ] **Qt6 Ekosistemi (Ortak Motor):**
  * [ ] `qt6-base`, `qt6-declarative` (QML), `qt6-wayland`, `qt6-svg`, `qt6-shadertools`.
* [ ] **Birincil Ortam — Hyprland + Caelestia Shell (`desktop-hyprland`):**
  * [ ] `Hyprland` (Modern C++23 tiling compositor) + `hyprutils` + `aquamarine` + `hyprlang` + `hyprcursor`.
  * [ ] **Quickshell:** C++ ve Qt6/QML tabanlı fluid masaüstü motoru.
  * [ ] **Caelestia Shell (`caelestia-shell`):** Bütünleşik hap bar, morphing kontrol merkezi, ses/ışık kaydırıcıları, medya çalar, uygulama başlatıcı.
  * [ ] **Matugen:** Duvar kağıdından anlık Material 3 renk paleti üreten Rust aracı.
  * [ ] **SWWW:** GPU destekli pürüzsüz dalgalı duvar kağıdı geçiş motoru.
  * [ ] **Klasik Araçlar:** `Kitty` (Terminal), `Thunar` (GUI Dosya Yöneticisi), `Yazi` (CLI Dosya Yöneticisi), `Neovim` (Editör), `Grim` + `Slurp` + `Swappy` (Ekran görüntüsü), `MPV` (Medya), `Hyprlock` (Kilit).
  * [ ] `xdg-desktop-portal` + `xdg-desktop-portal-hyprland`.
* [ ] **İkincil Ortam — KDE Plasma 6 (`desktop-plasma`):**
  * [ ] `KDE Frameworks 6 (KF6)` temel bileşenleri.
  * [ ] `Plasma Desktop` (KWin, Plasma Workspace, Dolphin, Kate, Konsole).
  * [ ] `xdg-desktop-portal-kde`.
* [ ] **Giriş Yöneticisi (Display Manager):**
  * [ ] `SDDM` (Wayland modunda, Caelestia / Material You temalı).

## Faz 8: Kurulum Sihirbazı (Installer) ve Canlı İmaj (Live ISO)

* [ ] **Canlı Sistem (Live Initramfs) Mimarisi:**
  * [ ] USB/CD algılama scripti (`findiso` / `LABEL=NOXOS_LIVE`).
  * [ ] `filesystem.squashfs` dosyasının `loop` üzerinden bağlanması.
  * [ ] `tmpfs` RAM disk üzerine `overlayfs` (lower=squashfs, upper=tmpfs) montajı.
  * [ ] `switch_root` ile canlı ortama geçiş ve SDDM otomatik canlı kullanıcı (`noxos`) oturumu.
* [ ] **Modüler NoxOS Installer:**
  * [ ] TUI (Terminal Arayüzü - `dialog`/`curses` veya Python tabanlı) veya hafif Qt6 GUI sihirbazı.
  * [ ] Disk bölümleme (GPT, EFI Sistem Bölümü + root ext4/btrfs).
  * [ ] Masaüstü Seçimi:
    * **Seçenek 1 (Varsayılan):** *NoxOS Caelestia Edition* (Hyprland + Quickshell Material You).
    * **Seçenek 2:** *NoxOS Plasma Edition* (KDE Plasma 6).
  * [ ] Kullanıcı oluşturma, root parolası, klavye düzeni, saat dilimi ve GRUB UEFI kurulumu.
* [ ] **Önyüklenebilir ISO Üretimi:**
  * [ ] `mksquashfs` ile kök sistemin sıkıştırılması (`zstd` algoritması ile).
  * [ ] GRUB EFI (`bootx64.efi` + `efiboot.img`) ve BIOS MBR hibrit önyükleme yapılandırması.
  * [ ] `xorriso` ile `NoxOS-1.0-x86_64.iso` imajının paketlenmesi.
* [ ] **Test & QA:**
  * [ ] QEMU / KVM ortamında UEFI + GPU geçişi (3D hızlandırma) ile canlı boot ve kurulum testleri.
