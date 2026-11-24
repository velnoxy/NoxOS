# NoxOS: Next-Generation Independent Linux Distribution

<p align="center">
  <img src="https://raw.githubusercontent.com/noxos-linux/art/main/banner.png" alt="NoxOS Banner" width="70%" onerror="this.style.display='none'"/>
</p>

NoxOS, sıfırdan (**Linux From Scratch 12.x & BLFS**) derlenmiş, saf x86_64 mimarisi için optimize edilmiş, kurumsal seviyede **DNF5 / RPM** paketleme altyapısına ve **Flatpak** uygulama desteğine sahip bağımsız, minimalist bir Linux işletim sistemidir.

Grafik yığınında tamamen modern **Wayland** mimarisini benimser. Birincil masaüstü olarak **Hyprland** üzerinde çalışan, **Quickshell (Qt6/QML)** ve **Matugen (Material You / M3)** destekli akıcı **Caelestia Shell** arayüzünü sunar.

---

## 🌟 Temel Mimarisi ve Kararlar

* **Saf Bağımsızlık & Kararlılık (LFS 12.x Temeli):** Başka bir dağıtımın doğrudan türevi değildir; tüm çekirdek bileşenler optimize edilerek inşa edilir.
* **Modern Paket Yöneticisi (DNF5 & RPM):**
  * Modern C++ ile yazılmış, `libsolv` SAT bağımlılık çözücülü, GPG imzalı kurumsal paket yöneticisi.
  * Hızlı paralel indirme (`max_parallel_downloads=10`) ve en hızlı ayna (fastestmirror) desteği.
* **Evrensel Uygulama & Oyun Desteği (Flatpak & Flathub):**
  * Çoklu mimari (Multilib) karmaşası olmadan; **Steam, Discord, Spotify, Wine** gibi 32-bit ve tescilli yazılımları izole sandbox ortamında Flathub üzerinden tek tıkla çalıştırma.
* **Modern Material You Masaüstü (Caelestia Shell):**
  * Android 14/15 benzeri akıcı, şekil değiştiren (fluid morphing) 120 FPS arayüz.
  * `Matugen` motoruyla duvar kağıdı değiştiğinde tüm sistemin renklerinin anında senkronize olması.
  * Quickshell (Qt6/QML) altyapısı sayesinde sıfır JavaScript/GJS gecikmesi.
* **Çift Masaüstü Seçeneği (Dual Edition):**
  * **NoxOS Caelestia Edition (Birincil):** Hafif, klavye odaklı, tiling Wayland deneyimi (~400MB boştaki RAM tüketimi).
  * **NoxOS Plasma Edition (İkincil):** Tam donanımlı, modern KDE Plasma 6 masaüstü ortamı.
* **Eksiksiz Donanım ve Taşınabilirlik Desteği:**
  * CPU Mikrokod (Intel & AMD) ve `linux-firmware` (/lib/firmware) entegrasyonu.
  * NVIDIA Wayland hibrit optimizasyonları (`modeset=1`, `preserve_video_memory`).
  * Dizüstü bilgisayarlar için `UPower`, `brightnessctl`, kapak kapatma (lid-switch) ve `power-profiles-daemon`.
  * Kesintisiz SSL doğrulaması için `systemd-timesyncd` (NTP) ve `systemd-resolved`.
* **Canlı Hibrit Önyüklenebilir ISO:**
  * RAM üzerinde çalışan Zstandard sıkıştırmalı `SquashFS` + `OverlayFS` mimarisi.
  * Modern UEFI (GPT) ve geleneksel BIOS (MBR) desteği.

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
├── ROADMAP.md          # Faz 1-8 detaylı geliştirme ve durum takip planı
├── README.md           # Proje tanıtımı ve mimari dokümantasyonu
├── scripts/            # LFS ve otomatik derleme scriptleri
│   ├── 00-check-host.sh      # Host sistem gereksinim doğrulama
│   ├── 01-prepare-env.sh     # Ortam değişkenleri ve dizin hazırlığı
├── configs/            # Sistem, donanım ve arayüz ayarları
│   ├── dnf/            # dnf.conf yapılandırması
│   ├── yum.repos.d/    # noxos.repo depo tanımları
│   ├── flatpak/        # flathub entegrasyon scripti
│   ├── modprobe.d/     # nvidia.conf modül parametreleri
│   ├── environment.d/  # nvidia-wayland.conf ortam değişkenleri
│   ├── systemd/        # lid-switch.conf ve ntp.conf servis ayarları
│   ├── fonts/          # Material Symbols ve Nerd Font yerel kuralları
│   ├── hyprland/       # hyprland.conf, animasyonlar, tuş atamaları
│   ├── caelestia/      # Caelestia Quickshell teması ve matugen scripti
│   └── etc/            # os-release, issue, fstab şablonları
├── installer/          # NoxOS kurulum sihirbazı (DNF5 + Flatpak entegre)
└── iso/                # Canlı ISO şablonları, GRUB ve initramfs kancaları
```

---

## 🚀 Başlangıç & Host Doğrulaması

Host ortamınızın LFS 12.x derleme gereksinimlerini karşıladığını doğrulamak için:
```bash
bash scripts/00-check-host.sh
```
