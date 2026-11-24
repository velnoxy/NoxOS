# NoxOS: Next-Generation Independent Linux Distribution

<p align="center">
  <img src="https://raw.githubusercontent.com/noxos-linux/art/main/banner.png" alt="NoxOS Banner" width="70%" onerror="this.style.display='none'"/>
</p>

NoxOS, sıfırdan (**Linux From Scratch 12.x & BLFS**) derlenmiş, x86_64 mimarisi için optimize edilmiş, bağımsız, minimalist ve fütüristik bir Linux işletim sistemidir.

Grafik yığınında tamamen **Wayland** mimarisini benimser. Birincil masaüstü olarak **Hyprland** üzerinde çalışan, **Quickshell (Qt6/QML)** ve **Matugen (Material You / M3)** destekli akıcı **Caelestia Shell** arayüzünü sunar.

---

## 🌟 Öne Çıkan Özellikler

* **Saf Bağımsızlık (LFS 12.x Tabanlı):** Başka bir dağıtımın (Debian, Arch, Fedora vb.) doğrudan çatallanması değildir. Çapraz derleyicisinden çekirdeğine kadar kaynak koddan inşa edilir.
* **Modern Material You Masaüstü (Caelestia Shell):**
  * Android 14/15 benzeri akıcı, şekil değiştiren (fluid morphing) 120 FPS arayüz.
  * `Matugen` motoruyla duvar kağıdı değiştiğinde tüm sistemin renklerinin anında senkronize olması.
  * Donanım hızlandırmalı Quickshell (Qt6/QML) altyapısı sayesinde sıfır JavaScript/GJS gecikmesi.
* **Çift Masaüstü Seçeneği (Dual Edition):**
  * **NoxOS Caelestia Edition (Birincil):** Hafif, klavye odaklı, tiling Wayland deneyimi (~400MB boştaki RAM tüketimi).
  * **NoxOS Plasma Edition (İkincil):** Tam donanımlı, modern KDE Plasma 6 masaüstü ortamı.
* **Özgün Paket Yöneticisi (`noxpkg`):**
  * `.nox` paket formatı (Zstandard sıkıştırması, JSON metadata, dinamik bağımlılık ve hook motoru).
  * Otomatik `ldconfig`, masaüstü veritabanı, font ve şema güncelleyici kancalar (hooks).
* **Canlı Hibrit Önyüklenebilir ISO:**
  * RAM üzerinde çalışan Zstandard sıkıştırmalı `SquashFS` + `OverlayFS` mimarisi.
  * Modern UEFI (GPT) ve geleneksel BIOS (MBR) desteği.
* **Modüler Kurulum Sihirbazı (`noxos-installer`):**
  * Disk bölümleme, kullanıcı tanımlama, donanım yapılandırma ve tek tıkla masaüstü ortamı seçimi.

---

## 🏗️ Sistem Mimarisi

```mermaid
flowchart TD
    subgraph Hardware ["Donanım Katmanı"]
        CPU["x86_64 CPU"]
        GPU["GPU (Intel / AMD / Nvidia)"]
    end

    subgraph KernelInit ["Çekirdek & Başlatma"]
        LinuxKernel["Linux Kernel 6.x (KMS/DRM, OverlayFS, Cgroups v2)"]
        SystemdInit["Systemd (Logind, Udev, Networkd)"]
        PipeWire["PipeWire + WirePlumber"]
    end

    subgraph CoreLibraries ["Temel Kütüphaneler"]
        Glibc["Glibc + Libstdc++"]
        Mesa["Mesa (Vulkan / OpenGL)"]
        Qt6Core["Qt6 (Base, Declarative QML, Wayland)"]
    end

    subgraph Desktops ["Masaüstü Katmanı"]
        subgraph CaelestiaDesktop ["NoxOS Caelestia Edition (Birincil)"]
            Hyprland["Hyprland (C++23 Wayland Compositor)"]
            Quickshell["Quickshell Engine"]
            CaelestiaShell["Caelestia Shell (Bar, Control Center, OSD)"]
            Matugen["Matugen (Dynamic Material 3 Colors)"]
        end

        subgraph PlasmaDesktop ["NoxOS Plasma Edition (İkincil)"]
            KWin["KWin Wayland"]
            Plasma6["KDE Plasma 6 Workspace"]
        end
    end

    Hardware --> KernelInit
    KernelInit --> CoreLibraries
    CoreLibraries --> Desktops
```

---

## 📂 Proje Dizin Yapısı

```text
NoxOS/
├── ROADMAP.md          # Faz 1-8 detaylı geliştirme ve durum takip planı
├── README.md           # Proje tanıtımı ve mimari dokümantasyonu
├── scripts/            # LFS ve otomatik derleme scriptleri
│   ├── 00-check-host.sh      # Host sistem gereksinim doğrulama
│   ├── 01-prepare-env.sh     # Ortam değişkenleri ve dizin hazırlığı
│   ├── 02-toolchain.sh       # Çapraz derleme araçları (Pass 1)
│   ├── 03-temp-tools.sh      # Geçici sistem araçları (Pass 2)
│   ├── 04-chroot-enter.sh    # Chroot sanal dosya sistemi ve geçiş
│   └── 05-build-iso.sh       # Live ISO ve SquashFS üretim scripti
├── noxpkg/             # Özgün paket yöneticisi kaynak kodları
│   ├── noxpkg.py       # Ana CLI yönetim aracı
│   ├── builder.py      # .nox paket inşa aracı (nox-build)
│   └── hooks.py        # Kurulum sonrası tetikleyici kancalar
├── recipes/            # Paket derleme tarifleri (Recipes)
│   ├── core/           # Temel sistem paketleri
│   ├── desktop/        # Hyprland, Caelestia, Qt6, KDE Plasma
│   └── apps/           # Kitty, Thunar, Neovim, Firefox vb.
├── configs/            # Sistem ve arayüz öntanımlı ayarları
│   ├── hyprland/       # hyprland.conf, animasyonlar, tuş atamaları
│   ├── caelestia/      # Caelestia Quickshell teması ve ayarları
│   └── etc/            # os-release, issue, fstab şablonları
├── installer/          # NoxOS kurulum sihirbazı (TUI/GUI)
└── iso/                # Canlı ISO şablonları, GRUB ve initramfs kancaları
```

---

## 🚀 Başlangıç & Host Ortamı

NoxOS derleme süreci, POSIX uyumlu bir Linux ortamı (Debian/Ubuntu önerilir) ve standart `ext4` dosya sistemi gerektirir.

### Host Gereksinimlerini Kontrol Etme:
```bash
bash scripts/00-check-host.sh
```

### Derleme Ortamını Başlatma:
```bash
source scripts/01-prepare-env.sh
```

---

## 📄 Lisans

NoxOS açık kaynaklı bir projedir ve bileşenleri GPL-3.0 ve MIT lisansları altında dağıtılır.
