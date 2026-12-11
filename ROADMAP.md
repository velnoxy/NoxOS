# NoxOS: Uygulama ve Doğrulama Yol Haritası (v5.0)

Bu dosya NoxOS'un hedef mimarisini, her işin gerçek durumunu ve kanıtını tek yerde tutar. Test ISO'sunun BIOS ve UEFI açılışı, LFS temel sistemi ve Faz 5'in zorunlu paketleri yerelde doğrulandı. NoxOS çekirdeğiyle açılan tam dağıtım, kurulu masaüstü ve disk kurulumu aşağıdaki kabul aşamalarına bağlıdır.

**Proje Adı:** NoxOS
**Mimari:** `x86_64` (LFS 12.4-systemd tabanı, BLFS ve DNF5/RPM hedefi)

**Paket Yöneticisi:** **DNF5** (Modern C++ motoru, `libsolv` SAT çözücü, `.rpm` formatı, GPG imza doğrulaması)
**Uygulama & 32-Bit Uyumluluk:** **Flatpak** (`flathub` entegrasyonu ile Steam, Discord, Spotify, Wine)
**Grafik Uygulama Mağazası:** **KDE Discover** (Kirigami / Qt6 tabanlı, Material 3 kart görünümü, Flathub + DNF birleşik desteği)
**Birincil Masaüstü:** **Hyprland + Caelestia Shell** (Quickshell / Qt6 QML / Matugen M3 / SWWW / OSD / Scratchpad / Pano)
**İkincil Masaüstü:** **KDE Plasma 6** (Qt6 ve KF6 ekosistemi). İlk sürümden sonraya ertelendi (bkz. Bölüm 3).
**Grafik Yığını:** Wayland Native (Mesa / Vulkan / PipeWire / WirePlumber)
**Donanım & Firmware:** `linux-firmware` + CPU Mikrokod (Intel/AMD) + Hibrit NVIDIA sürücüleri
**Init & Sistem Servisleri:** `systemd` (Logind, Udev, Timesyncd, Resolved, ZRAM Swap, Firewalld, CUPS)
**Terminal & Kabuk:** `Kitty` + `Starship` (Material Prompt) + `Fastfetch` (NoxOS ASCII) + `eza` + `bat` + `zoxide`
**Canlı Sistem (Live ISO):** OverlayFS + SquashFS (Zstd) + Hibrit UEFI/BIOS El-Torito Önyükleyici
**Otomasyon & CI/CD:** GitHub Actions tabanlı otomatik ISO ve paket derleme hattı

---

## 1. Nasıl okunur

Her iş **tek bir kimlik** taşır (`F5-04` gibi: faz + sıra). Eski kimlikler (`P0-04`, `K-01`, `H-02` ...) parantez içinde korunur, böylece geçmiş notlar ve PR'lar izlenebilir kalır (K-16).

- `[x]` **Tamam:** uygulandı ve kabul testi geçti; kanıt satırda yazılı.
- `[ ]` **Açık:** başlanmadı ya da yalnızca yapılandırma taslağı var.
- **Kısmi iş:** üst madde `[ ]` kalır; altında biten kısım ayrı bir `[x]`, kalan kısım ayrı bir `[ ]` alt madde olarak yazılır. Üst madde, alt maddelerin hepsi `[x]` olunca işaretlenir.

**Kanıt türleri:** `Y` = yerel WSL2 + QEMU (TCG, KVM yok), `CI` = GitHub Actions, `HW` = fiziksel donanım. Bugüne kadarki kanıtların tamamı `Y`; **hiçbir faz CI'da uçtan uca koşmadı ve fiziksel donanımda denenmedi.**

**Kurallar**
- Bir dosyanın bulunması, özelliğin hedef sisteme kurulup çalıştığı anlamına gelmez. Yapılandırma taslağı, sözdizimi kontrolü veya tarayıcı boot simülatörü tek başına kanıt değildir.
- Paket maddelerinde `[x]` = kuruldu **ve** VM testinde çalıştığı doğrulandı. Gerçek donanım, CI ve masaüstü entegrasyonu ilgili fazın ve Faz 9 matrisinin ayrı maddeleridir.
- Başarısız iş sonraki fazı başlatmaz. Bölümleme, biçimlendirme, mount, kullanıcı/parola değişikliği, anahtar üretimi ve yayın işlemleri yalnızca izole hedefte ve açık onayla yürütülür.
- Kaynak özetleri (`sha256`) çoğunlukla ilk indirmeden sabitlenmiştir (TOFU); resmi liste veya imzayla eşleşenler günlükte belirtilir. İmza doğrulaması F0-02 kapsamındadır.

## 2. Genel durum

| Faz | Durum | Kanıt | Engel / sıradaki iş |
|---|---|---|---|
| 0 Kapsam ve sözleşme | Kısmi | 90 LFS kaynağı doğrulandı, 170+ paketlik manifest | BLFS imza doğrulaması, lisans/test kaydı (F0-02, F0-04) |
| 1 Host ortamı | Tamam | Host kontrolü, 28 yerel test (WSL) | - |
| 2 Cross-toolchain | Tamam | Çapraz C/C++ ELF64 doğrulaması | - |
| 3 Geçici araçlar, chroot | Tamam | Chroot'ta yerel derleme, PTY | - |
| 4 Nihai temel sistem | Kısmi | 79/79 paket, `systemd 257.8` açıldı, RPMDB'ye kayıtlı (Y) | GCC tam test paketi (F4-04) |
| 5 Servisler ve donanım | Kısmi | 13 VM kontrolü BIOS+UEFI (Y) | CUPS/SANE, NVIDIA, Secure Boot imzalama, mikrokod initramfs, CI |
| 6 DNF5/RPM ve Flatpak | Kısmi | `rpm` 4.20.1 + Sequoia, `dnf5` imzalı depo, işlem testleri (eşzamanlı ve yarıda kesilen dahil), `nox`, RPMDB bootstrap (188 paket), Flatpak ve `bwrap`, LLVM/Rust/Go araç zinciri, `podman` + `distrobox`; depo `depo.velnoxy.lol`'de canlı; 20 VM kontrolü BIOS+UEFI (Y) | Flathub ağ testi (gerçek ağda), `aardvark-dns`, `nox deb2rpm` ve distrobox kutuları, CI |
| 7 Grafik ve masaüstü | Açık | Yapılandırma dosyaları; grup 1 (Wayland, X, Mesa, fontlar) derleniyor | Mesa, Qt6, Hyprland/Caelestia, uygulamalar, Discover (Plasma ertelendi) |
| 8 Kurucu ve live ISO | Kısmi | Test ISO'su BIOS+UEFI'de `systemd`'ye açıldı (Y) | Calamares, kurucu işlem motoru, SDDM autologin, CI ISO |
| 9 Doğrulama matrisi | Açık | - | Matrisin tamamı |

Eski öncelik listesi (P0/P1/P2) ve tarama bulguları (H/T) bu tablonun maddelerine taşındı; eşleme için bkz. 7. bölüm.

## 3. Kayıtlı kararlar

- **Paket yöneticisi:** DNF5/RPM. Kurulu sistemde paket sahipliği RPMDB'de, işlemler `dnf5`'te; `nox` yalnızca kullanıcı arayüzü. `.nox` prototipi kaldırıldı.
- **RPM sürümü:** `rpm` 4.20.1 + `rpm-sequoia` 1.10.3 (OpenSSL arka ucu). 4.20 OpenPGP ayrıştırmasını yalnızca Sequoia'ya (Rust) bırakıyor; Sequoia olmadan derlenen `rpm` her imzayı reddeder (T-08).
- **Kurucu:** Calamares (K-01). Python önizlemesi geliştirme tanılaması olarak kalır.
- **Yetkilendirme:** PAM (`linux-pam` 1.7.1) + polkit 126; `shadow` ve `systemd` PAM'lı derlenir.
- **Secure Boot açık**, LUKS2, live kurtarma, güvenli grafik, medya bütünlüğü ve Windows yanına kurulum ilk sürüme dahil (O-01..O-05).
- **Tarayıcı:** Helium (Firefox yerine). **Ağ:** NetworkManager + iwd. **Zram:** kendi `noxos-zram.service` (`zram-generator` Rust gerektirdiği için atlandı).
- **Paket deposu:** `https://depo.velnoxy.lol/` (Cloudflare R2, kullanıcının `velnoxy.lol` alan adı). Paket ve depo meta verisi imzası zorunlu (`gpgcheck=1`, `repo_gpgcheck=1`).
- **Ağır derlemeler yerelde** (WSL `NoxOS-LFS`); CI iş akışı hazır ama uçtan uca koşmadı.
- **CPU tabanı:** dağıtılan her ikili `x86-64` taban işlemcide çalışmalı; `scripts/scan-cpu-instructions.sh` ve VM testi bunu denetler.
- **Masaüstü kapsamı (8 Aralık 2026):**
  * İlk sürümde tek masaüstü Hyprland + Caelestia.
  * KDE Plasma 6 (KWin, Plasma Desktop, Dolphin, Kate, Konsole, Spectacle, `xdg-desktop-portal-kde`, `polkit-kde-agent`) sonraki sürüme ertelendi. Sebep: ~120–150 ek paket ve her Plasma/Frameworks güncellemesinde yeniden derleme, test ve imzalı yayın yükü.
  * KDE Discover kalıyor; yalnızca onun istediği KF6 alt kümesi (Kirigami ve ~30–40 kütüphane) ile PackageKit derlenir.
  * Qt6 ve Mesa, KDE'nin de isteyeceği özelliklerle derlenir; Plasma sonradan eklendiğinde temel yeniden derlenmez.
- **ISO önceliği (8 Aralık 2026):**
  * Hedef, en kısa sürede açılan ve test edilebilen bir live ISO. Paket yönetimi (`nox`, `dnf5`, Flatpak) bu ISO'da bulunur.
  * Sıra: Faz 7 grup 1 (Wayland, Mesa) → Qt6 (Quickshell'in istediği modüller) → Hyprland + Quickshell + Caelestia ve temel araçlar (Kitty) → Faz 8 live ISO.
  * Discover, güncelleme bileşeni (F7-UPD) ve uygulamaların çoğu ISO testinden sonra gelir; testte çıkan eksikler bu listeye eklenir.

## 4. Fazlar

### Faz 0: Sabitlenmiş Kapsam ve Derleme Sözleşmesi

* [x] **F0-01 Kaynak sürümleri sabit.** LFS 12.4-systemd (90 kaynak ve yama, MD5/SHA-256) ve Linux 6.16.1 `scripts/verify-sources.py` ile doğrulanır. Kanıt: Y.
* [ ] **F0-02 BLFS manifesti ve güven doğrulaması (P1-01).**
  * [x] `sources/noxos-blfs-manifest.json` 170+ paket için kaynak, bağımlılık ve SHA-256 tutar; `verify-sources.py` bağımlılık grafiğini denetler.
  * [ ] Özetlerin çoğu ilk indirmeden sabitli, imzalar doğrulanmadı; masaüstü ve donanım profilleri `sources/noxos-desktop-manifest.json` içinde, Faz 7 paketlerinin hash'leri yok. Eksik veya yanlış hash'li kaynak derlemeyi durdurmalı (şu an durduruyor, ama imza yok).
* [x] **F0-03 Derleme ortamı.** `NoxOS-LFS` adlı Ubuntu 24.04.5 WSL2 örneği, `/mnt/noxos` Linux dosya sisteminde; CI aynı sürüm ailesini kullanır.
* [ ] **F0-04 Tarif başına kayıt.**
  * [x] Kaynak, bağımlılık, prefix ve test günlüğü var.
  * [ ] Lisans kaydı ve paket başına test kaydı.
* [x] **F0-05 İlk teslimatlar ve kabul ölçütleri ayrıldı.** Temel rootfs kendi çekirdeğiyle VM konsoluna açılır; minimal ISO SeaBIOS ve OVMF'de canlı konsola ulaşır; paket yönetimi izole hedefte imzalı RPM depo işlemlerini geçer; masaüstü profilleri yeni kullanıcıyla çevrimdışı oturum açar; kurulu sistem ISO çıkarıldıktan sonra sanal diskten açılır.
* [x] **F0-06 Önyükleme hedefi.** UEFI (`x86_64-efi`) ve BIOS (`i386-pc`) hibrit live ISO; hedef disk kurulumu ikisini de hedefler. Secure Boot açık hedeflendi (uygulama F5-22, F8, Faz 9).

**Geçiş koşulu:** Sürüm/kaynak manifesti, seçilmiş Linux ortamı ve her teslimatın test edilebilir çıktısı olmadan Faz 2 derlemesine başlanmaz (sağlandı).


### Faz 1: Host Geliştirme Ortamı ve İzolasyon

* [x] **Host doğrulama (P0-01):** LFS 12.4-systemd doğrulaması `sudo bash scripts/check-host-isolated.sh` ile geçti (özel mount namespace, derleme kullanıcısı, çekirdek/PTY/awk/yacc/C++ denetimi); `python3 -B -m unittest discover -s scripts -p 'test_*.py'` WSL'de 28 test geçer (Windows'ta kodlama yüzünden iki test düşer, H-06). Kanıt: Y. Derleme ortamının ve kaynak manifestinin seçimi Faz 0 kapsamındadır.
* [x] **Derleme kökü:** `01-prepare-env.sh init` LFS'nin birleşik `/usr` düzenini ve kullanıcı sahipliğini hazırlar. `shell` temiz ortamı ayrıcalıksız kullanıcı olarak başlatır. CI, Ubuntu 24.04 üzerinde test edilmiş host sürümlerini zorunlu tutar.
* [x] **İzole Derleme Ortamı:**
  * [x] Ubuntu 24.04.5 WSL2 Linux dosya sistemi.
  * [x] Ayrıcalıksız `noxos` kullanıcısı ve kullanıcı profil dosyalarını yüklemeyen temiz derleme kabuğu.
  * [x] `/mnt/noxos`, `/mnt/noxos/sources` ve `/mnt/noxos/tools` dizinleri hazırlandı.
  * [x] `NOXOS_TGT=x86_64-noxos-linux-gnu`, `LC_ALL=POSIX`, `MAKEFLAGS="-j$(nproc)"` ile çapraz derleme başlatıldı.

**Geçiş koşulu:** Hazırlık, yönetici dizin/sahiplik adımı ve sınırlı kullanıcı derleme adımı olarak ayrılır. `01-prepare-env.sh` export'larının ayrı süreçten çağıran shell'e dönmediği dikkate alınır; temiz ortam ve kullanım biçimi belgelenir. Host kontrolü hatalı fixture'da başarısız, uygun Linux ortamında başarılı çıkış üretir.

### Faz 2: Cross-Toolchain (Çapraz Derleme Araçları)

`scripts/02-build-toolchain.sh`, LFS 12.4-systemd Bölüm 5 sırasını kaynak manifestinden okuyarak uygular. Binutils ve GCC ana makinede çalışan çapraz araçlardır ve `/tools` altında kalır. Çekirdek API başlıkları, Glibc ve Libstdc++ hedef köke kurulur. Başarılı aşamalar, günlükleriyle birlikte `sources/.toolchain` altında kaydedilir. Çapraz derleme geçişi, hedef ELF başlıkları, yükleyici, kütüphane çözümleme ve örnek C/C++ programlarıyla doğrulanır.

* [x] **Binutils (Pass 1):** Binutils 2.45 `/mnt/noxos/tools` altına kuruldu. `x86_64-noxos-linux-gnu-ld` ve `readelf` derleme kullanıcısıyla çalıştırıldı.
* [x] **GCC (Pass 1):** GCC 15.2.0 hedef üçlüsü için kuruldu. Çapraz C ve C++ derleyicilerinin ürettiği nesneler `readelf` ile ELF64 x86-64 olarak doğrulandı.
* [x] **Linux API Headers:** Linux 6.16.1 başlıkları hedef `/usr/include` altına kuruldu. `linux/version.h` ve `asm/unistd.h` doğrulandı.
* [x] **Glibc:** Geçici Glibc 2.42 kuruldu. Çapraz C programı, `/lib64/ld-linux-x86-64.so.2` hedef yorumlayıcısı ve `/mnt/noxos/usr/lib/libc.so.6` ile çalıştı. Nihai Glibc ve yerel ayarlar Faz 4 kapsamındadır.
* [x] **Libstdc++ (Pass 1):** Libstdc++ hedef köke kuruldu. Çapraz C ve C++ programları ELF64 x86-64 olarak doğrulandı. Başlangıç nesneleri, yükleyici, Glibc ve Libstdc++ `/mnt/noxos` içinden kullanıldı. İki program çalıştı.

**Geçiş koşulu:** Derleme sırası tarif manifestinde sabittir. Çapraz araçlar yalnız hedef prefix'lere kurulur; örnek C/C++ çıktılarının mimarisi, dinamik bağlayıcısı ve bağımlılıkları hedef sisteme aittir. Başarısız tarif geçişi durdurur; host dizinlerine kurulum yapılmaz.

### Faz 3: Geçici Araçlar ve Chroot İzolasyonu

`temporary-tools-order.txt` Bölüm 6 çapraz araç sırasını kaydeder. `03-build-temporary-tools.sh` hedef dosyaları ve bağımlılıklarını denetler. `04-enter-chroot.sh` ayrı mount ve PID namespace içinde Bölüm 7 tariflerini çalıştırır. Bu aşamanın geçişi, hedef `/usr` ile yerel derleme ve PTY testinin çalışmasıyla doğrulanır.

* [x] **Geçici Çapraz Araçlar:** Bölüm 6'daki 17 araç, Binutils ve GCC Pass 2 dahil, `/mnt/noxos` altında kuruldu. Her aşamanın hedef yükleyici, bağımlılık ve sürüm testi `sources/.temporary-tools` altında kaydedildi.
* [x] **Sanal Çekirdek Dosya Sistemleri:** `/dev` ve `/run` için ayrı tmpfs, `/proc` için ayrı PID namespace ve salt okunur `/sys` kuruldu. PTY hedef ortamda açıldı. Dış namespace, hedef mount'larını görmüyor.
* [x] **Chroot Ortamına Geçiş:** Temiz hedef `PATH` içinde C programı derlendi ve çalıştırıldı.
* [x] **FHS ve Temel Dosyalar:** Birleşik `/usr` düzenindeki `/bin` ve `/sbin` ile `/var`, `/etc`, `/root`, `/home` kullanılarak Bölüm 7 derlemesi çalıştı.

* [x] **Chroot içi geçici paketler:** Gettext, Bison, Perl, Python, Texinfo ve Util-linux LFS Bölüm 7 sırasıyla kuruldu. Altı aşama ve son çalışma testi başarıyla tekrar doğrulandı.
* [x] **Mount ve ortam sözleşmesi:** Chroot ayrı mount ve PID namespace kullanır. Başarılı çalıştırma ve kontrollü hata sonrasında dış namespace'te bağ kalmadı. Hata kodu korundu ve yeniden giriş çalıştı. Faz 4 açılışında dosya sahipliği hedef içinde `root` hesabına geçirildi. Bölüm 7 tekrar çalıştığında tamamlanmış paketler doğrulanıp atlandı.

**Geçiş koşulu:** Geçici araçlar chroot içinde host araçlarına/kitaplıklarına yaslanmadan çalışır. Montajlar oluşturulup kaldırılabilir; kesilen derleme güvenli biçimde aynı aşamadan sürdürülebilir.

### Faz 4: Nihai Temel Sistem Paketleri

`05-prepare-final-system.sh` sabit LFS r12.4 ve jhalfs revizyonlarından 79 tarif üretir, arşiv adlarını manifestle karşılaştırır ve Bash sözdizimi kontrolü yapar. `04-enter-chroot.sh --build-final` hedef içi kurulumu sürdürür. Tarif hashi, paket ve test günlükleri ile değişen hedef dosyalar `sources/.final-system` altında kaydedilir. GMP ve libffi tarifleri CPU'ya özgü talimatlar üretmesin diye jenerik derlenecek şekilde yamalanır (H-01).

* [x] **F4-01 Kalıcı toolchain.** `Binutils`, `GMP`, `MPFR`, `MPC`, `GCC (C/C++)`, `Glibc` (upstream testleri geçti). Kanıt: Y.
* [x] **F4-02 Tam temel paket grafiği (P1-09).** Bölüm 8'in 79 paketi `systemd 257.8`, Python, Meson ve Ninja dahil kuruldu (`.final-system/verified`). Kanıt: Y.
* [x] **F4-03 Temel sistem araçları.** `Coreutils`, `Diffutils`, `Findutils`, `Gawk`, `Grep`, `Gzip`, `IPRoute2`, `Kmod`, `Make`, `Patch`, `Tar`, `Util-linux`, `E2fsprogs`, `Procps-ng`, `Vim`, `OpenSSL`, `Shadow` (Faz 5'te PAM'lı yeniden derlendi).
* [ ] **F4-04 GCC tam test paketi.**
  * [x] `gcc` `--testsuite 0` ile derlendi, bağlayıcı/CRT testi geçti.
  * [ ] Tam test paketi Faz 9'da.
* [x] **F4-05 Paketlenebilir kurulum / RPM sahiplik geçişi.** Temel sistemin dosyaları RPM veritabanına kaydedildi (F6-06). Kanıt: Y, BIOS+UEFI, `rpmdb` kontrolü.

**Geçiş koşulu:** Nihai toolchain ve temel kullanıcı alanı geçici `$NOXOS/tools` dizinine ihtiyaç duymadan çalışır; hedef dosya manifesti ve tarif günlükleri incelenebilir (sağlandı).

### Faz 5: Init, Çekirdek, Donanım ve Sistem Servisleri

`scripts/10-build-phase5.sh` Faz 5 paketlerini (71 aşama, bağımlılıklar ve yeniden derlemeler dahil) tek sırayla derler; `iso/test-phase5-services.sh` **21 kontrolü** BIOS ve UEFI'de çalıştırır (Faz 5: `base`, `dbus`, `glib`, `iwd`, `networkmanager`, `tools`, `audio`, `pam`, `polkit`, `storage`, `power`, `firewall`, `system`; Faz 6: `dnf`, `flatpak`, `rpmdb`, `dnftx`, `nox`, `toolchain`, `podman`; Faz 7: `graphics`). Sonuçlar konsol yerine ikinci seri porta (`ttyS1`) yazılır, hizmet başlatmaları `timeout 60` ile sınırlıdır. Kanıtların tümü yerel (Y); CI'da çalışmadı (F5-30).

**Sistem, kimlik ve yetki**
* [x] **F5-01 systemd, logind, udev, journald** (LFS Bölüm 8, PAM'lı yeniden derlendi). Kanıt: Y, `base` ve `pam` kontrolleri.
* [x] **F5-02 `systemd-timesyncd`, `systemd-resolved`, `systemd-networkd`** etkin ve çalışıyor. Kanıt: Y, `base`.
* [x] **F5-03 ZRAM (`noxos-zram.service`).** `zram0` takas olarak aktif. `zram-generator` Rust gerektirdiği için kullanılmıyor. Kanıt: Y, `base`.
* [x] **F5-04 D-Bus 1.16.2 + glib 2.84.4 + pcre2.** Sistem veriyolu, `messagebus`, `gdbus` çalışıyor. Kanıt: Y, `dbus` ve `glib`.
* [x] **F5-05 Linux-PAM 1.7.1, PAM'lı `shadow` ve `systemd`, `sudo`.** `/etc/pam.d` `pam-config` aşamasında yazılır (shadow'un örnek dosyaları ezmesin diye aşamadan kaldırıldı); `su` PAM yığını ve `pam_systemd` doğrulandı. Kanıt: Y, `pam`.
* [x] **F5-06 polkit 126** (`duktape` ile) ve `polkitd` eylem listesi. Polkit agent (Hyprland/KDE) Faz 7'de. Kanıt: Y, `polkit`.
* [x] **F5-07 Sistem kimliği:** hostname, hosts, `resolv.conf` bağı, nsswitch, `locale.conf` (`tr_TR.UTF-8`), `vconsole.conf`. Kanıt: Y, `base`.
* [ ] **F5-08 Erken boot ve donanım doğrulaması.** Initramfs içeriği, erken mikrokod sırası, GPU'ya özel ayarlar ve kernel/modül/initramfs güncellemesi birlikte test edilmedi.

**Ağ**
* [x] **F5-09 iwd 3.12 + ell 0.83** (kablosuz yığın ve Wi-Fi sürücü modülleri çekirdekte). Sanal `mac80211_hwsim` aygıtı görülüyor. Kanıt: Y, `iwd`.
* [ ] **F5-10 NetworkManager 1.50.0**
  * [x] Kuruldu (iwd arka ucu, `polkit=true`, `crypto=null`, `libndp`, `curl`, `libxml2`/`libxslt`). VM'de Wi-Fi aygıtını listeler. Kanıt: Y, `networkmanager`.
  * [ ] GnuTLS ile 802.1X, `NetworkManager-wireguard`/`openvpn`, `systemd-networkd` ile arayüz yönetimi ayrımı.
* [ ] **F5-11 firewalld 2.3.1**
  * [x] Kuruldu (nftables arka ucu; `firewall-cmd --state` = `running`). Çekirdeğe `NFT_MASQ/REJECT/FIB/LOG/LIMIT` ve IPv4/IPv6 tabloları eklendi. Kanıt: Y, `firewall`.
  * [ ] `zapret2` tablosuyla birlikte çalışma, bölge ve ön ayarlar (Faz 9).
* [ ] **F5-12 Zapret2**
  * [x] Kuruldu (`nfqws2` + `nftables` + `libnetfilter_queue` + `luajit`; `zapret2.service`, `nox zapret2`). Servis ve `nft` tablosu çalışıyor, 16 profilin tamamı `nfqws2` ile doğrulandı. Kanıt: Y, `base`.
  * [ ] 16 presetin servis altında testi (Faz 9).
* [ ] **F5-13 Bluetooth (`bluez` 5.83).**
  * [x] `bluetoothctl` mevcut.
  * [ ] `bluetoothd` hizmeti ve adaptörle test.
* [x] **F5-14 curl 8.23.0 (OpenSSL), Git 2.50.1, CA paketi** (Mozilla paketi, `/etc/ssl/certs` özet bağlantılarıyla). Kanıt: Y, `system`/`networkmanager`.
* [ ] **F5-15 `Wget`.**

**Ses**
* [x] **F5-16 PipeWire 1.4.9 + WirePlumber 0.5.12** (+ `alsa-lib`, `libsndfile`, `lua`). Çekirdek başlar ve `wpctl status` yanıt verir. Kanıt: Y, `audio`.
* [ ] **F5-17 `pavucontrol`** ve gerçek ses donanımıyla test (Faz 7, Faz 9).

**Disk ve dosya sistemleri**
* [x] **F5-18 `ntfs-3g`, `exfatprogs`, `dosfstools`.** Araçlar çalışıyor. Gerçek mount/biçimlendirme testi Faz 9 matrisinde. Kanıt: Y, `tools`.
* [ ] **F5-19 udisks2 2.10.1**
  * [x] Kuruldu (`libblockdev` 3.3.1: part, loop, swap, mdraid, fs, crypto, nvme). `udisksctl status` yanıt veriyor. Kanıt: Y, `storage`.
  * [ ] `Tumbler` (dosya önizleme), gerçek USB aygıtıyla test.
* [ ] **F5-20 cryptsetup 2.7.5 (OpenSSL arka ucu) + lvm2 2.03.32**
  * [x] Kuruldu (O-01 desteği). Araçlar çalışıyor. Kanıt: Y, `storage`.
  * [ ] `luksFormat`/açma işlevsel testi, initramfs kilit açma, Calamares akışı.

**Güç ve donanım**
* [x] **F5-21 UPower 1.90.9, power-profiles-daemon 0.30, brightnessctl 0.5.1.** Hizmetler başlıyor. VM'de güç sürücüsü yok; gerçek donanımda profiller Faz 9'da. Kanıt: Y, `power`.
* [ ] **F5-22 `systemd-logind` Lid Switch yapılandırması** (kapak kapanınca askıya alma).
* [ ] **F5-23 Mikrokod.**
  * [x] `intel-ucode` (20250512) ve `amd-ucode` (linux-firmware içinden) `/usr/lib/firmware` altında.
  * [ ] İnitramfs'e erken cpio olarak gömme (F8-03).
* [x] **F5-24 `linux-firmware` alt kümesi (20261124) + `wireless-regdb`.** Wi-Fi (`intel/iwlwifi`, ath9k/10k/11k/12k, rtw88/89, rtlwifi, mediatek, brcm), Bluetooth, Intel/AMD GPU. Tam paket değil; firmware dosyasının varlığı yükleme kanıtı değildir (F9 donanım matrisi). Kanıt: Y, `system`.
* [x] **F5-25 Gömülü çekirdek seçenekleri** (`OVERLAY_FS`, `SQUASHFS`, `ISO9660_FS`, `LOOP`, `CGROUPS`, `DEVTMPFS`, nftables/NFQUEUE, `ZRAM`, `DM_CRYPT`, `DRM_SIMPLEDRM`, FUSE/USER_NS/VETH, kablosuz yığın) ve `modules_install`; `06-build-kernel.sh` her seçeneğin `.config`'e girdiğini doğrular. Kanıt: Y.
* [ ] **F5-26 NVIDIA hibrit desteği (P1-11).** Turing (RTX 20 / GTX 16) ve sonrası için `nvidia-open` 620.73.04 (resmi `.run`, SHA-256 NVIDIA'nın yayımladığıyla doğrulandı); `nvidia-drm.modeset=1`, melez dizüstüde masaüstü iGPU'da kalır, `prime-run` ile uygulama bazlı yönlendirme.
  * [x] Mesa NVK + nouveau (GSP donanım yazılımı bağlantıları dahil) derlendi; RTX 40 (Lenovo 82XV) açılışı gerçek donanımda denendi.
  * [x] `scripts/07-build-nvidia.sh`: modülleri `06-build-kernel.sh` çıktısındaki çekirdeğe karşı derler (vermagic denetimi), kullanıcı alanını (libglvnd çakışmayan kütüphaneler, EGL/GBM/Vulkan tanımları, GSP firmware, uyku/uyanma birimleri, `prime-run`) bir hazırlık köküne kurar. `--nvidia` profili: `blacklist nouveau`, `modules-load.d`, modprobe seçenekleri; genel `GBM_BACKEND`/`__GLX_VENDOR_LIBRARY_NAME` kaldırıldı (melez dizüstüde oturumu NVIDIA'ya zorlardı), `LIBVA_DRIVER_NAME=nvidia` kaldırıldı (sürücüsü yok).
  * [x] Derleme doğrulandı (6.16.1-noxos, 4 modül, vermagic uyuşuyor, 41 kütüphane; `libX11`/`libdrm`/`libgbm`/`libwayland` yalnız derleme makinesinde yok, imajda Mesa/Wayland sağlar). Hazırlık kökü ~1 GB açık halde (CUDA, NGX, OptiX kütüphaneleri çoğunluk): ISO'ya girmeden önce ayıklanabilir paketler (`libcuda`, `libnvidia-nvvm`, `libnvidia-ngx`, `libnvoptix`) belirlenmeli.
  * [ ] Hazırlık kökünün ISO/RPM'e girmesi ve profilin seçilmesi: GPU algılayıp nvidia/nouveau seçen bir mekanizma (canlı ISO'da iki sürücü aynı anda yüklenmemeli), `nvidia-utils` RPM'i, her çekirdek güncellemesinde modülün yeniden derlenmesi.
  * [ ] Gerçek donanımda test: ekran açılışı, melez geçiş (`prime-run glxinfo`), askıya alma/uyanma (`nvidia-suspend.service`), Secure Boot'ta modül imzası (MOK).
* [ ] **F5-27 `CUPS` ve `SANE`** (yazıcı/tarayıcı).
* [ ] **F5-32 Geniş donanım desteği (çekirdek ve firmware).** Şu an `configs/kernel/live-x86_64.config` yalnız seçilmiş sürücüleri açıyor; seçilmeyen çip desteksiz kalır (örnek: RTL8852BE için `RTW89_8852BE` yok, yalnız `RTW89_8852AE` var).
  * [ ] Sürücü ailelerinin tamamı modül olarak: Wi-Fi (Intel, Atheros, Realtek rtw88/rtw89/rtl8xxxu, MediaTek, Broadcom, Qualcomm, USB), Ethernet (r8169, e1000e, igb, igc, ixgbe, USB), Bluetooth (`btusb`, `btrtl`, `btintel`, `btmtk`, `btbcm`), GPU (amdgpu, i915/xe, nouveau), ses (HDA, SOF, USB), giriş (I2C-HID, dokunmatik yüzey), UVC kamera. Orta yol: yaygın aileler (~600–900 modül, tahmin ~15–20 dk derleme); tam küme: ~4000 modül (tahmin ~45–75 dk, mevcut 66 modüllü derleme ~5 dk sürdü). Her istek `06-build-kernel.sh` doğrulamasından geçmeli.
  * [ ] `build-phase5-chroot.sh` firmware kırpmasının (satır ~721) tam `linux-firmware`'e genişletilmesi; ISO boyutu etkisi ölçülecek.
  * [ ] Donanım matrisi: gerçek makinelerde Wi-Fi/Ethernet/BT/ses/GPU kanıtı (F9). İlk hedef makine: RTL8852BE Wi-Fi, RTL8168 Ethernet, Realtek Bluetooth.

**Boot ve güvenlik zinciri**
* [ ] **F5-28 `shim` 16.1 + `efibootmgr` 18.**
  * [x] Derlendi, imzasız; `efibootmgr` ve `shimx64.efi` varlığı doğrulandı.
  * [ ] İmzalı GRUB/Linux/modül hattı, MOK, OVMF Secure Boot testi (F8, T-05).
* [ ] **F5-29 Plymouth 24.004.60 (P2-01)**
  * [x] Kuruldu (`freetype`, `libevdev`, `libxkbcommon`, `libpng`, `libdrm` ile). `plymouth` çalışıyor.
  * [ ] `noxos` teması (`configs/plymouth/noxos/`) gerçek eklentiyle initramfs'e gömülsün, `quiet splash` ve metin fallback testi.

**Derleme hattı**
* [ ] **F5-30 Faz 5'in CI'da koşması (H-02, H-03).** `10-build-phase5.sh` temiz kökte hatasız tamamlanır ve VM testi CI'da geçer.
* [x] **F5-31 CPU taban denetimi.** `scripts/scan-cpu-instructions.sh` derleme kökünde izin listesi dışı AVX/BMI2/ADX bulmuyor; VM testi `qemu64` tabanında geçiyor. Kanıt: Y.

**Geçiş koşulu:** Temel sistem VM'de init ve konsola açılır; DNS, ağ, saat, zram ve seçilen servisler sağlık kontrollerini geçer (sağlandı, Y). Seçilen donanımda ses, güç ve suspend/resume sonuçları kaydedilir (açık, HW). Firmware veya modül dosyasının varlığı tek başına test sonucu değildir.

### Faz 6: Modern Paket Yöneticisi (DNF5 / RPM) & Flatpak

`scripts/11-build-phase6.sh` / `build-phase6-chroot.sh` ayrı bir durum dizini (`.phase6`) kullanır. Doğrulama `iso/test-phase5-services.sh` içindeki `dnf` kontrolüyle yapılır: VM içinde imzalı ve imzasız RPM üretilir, `createrepo_c` ile depo oluşturulup `repomd.xml` imzalanır, `dnf5 --installroot` ile kurulum denenir.

* [x] **F6-01 RPM motoru (`rpm` 4.20.1 + `rpm-sequoia` 1.10.3).** SQLite/NDB, OpenPGP Sequoia (Rust, OpenSSL kripto arka ucu). `rpmbuild` paket üretir, `rpmsign` ed25519 anahtarıyla imzalar (VM testi ed25519 kullanır), `rpm` imzayı doğrular. Eski 4.19 dosyaları kurulumdan önce adıyla silinir (karışık kurulum "Duplicate Os entries" verir). Kanıt: Y, BIOS+UEFI, `dnf` ve `toolchain` kontrolleri (T-08).
* [x] **F6-02 `libsolv` 0.7.41, `librepo` 1.22.1, `createrepo_c` 1.2.6, `dnf5` 5.4.9.0** (`fmt`, `toml11`, `libarchive`, `sqlite`, GnuPG zinciri: `libgpg-error`, `libassuan`, `npth`, `libgcrypt`, `libksba`, `gnupg` 2.4.8 `dirmngr`/`gpgsm`/`scdaemon` kapalı, `gpgme`). VM'de: yerel depo `createrepo_c` ile üretilir ve `repomd.xml` imzalanır; `dnf5 --installroot` imzalı paketi kurar, imzasız paketi reddeder, `repomd.xml` bozulunca depoyu reddeder (`gpgcheck=1`, `repo_gpgcheck=1`). Kanıt: Y, BIOS+UEFI, `dnf` kontrolü. `sdbus-c++` 2.4.0 ile `automatic`, `needs_restarting` ve diğer eklentiler ile systemd entegrasyonu (offline işlem, kapanma engelleme) açık; D-Bus arka plan hizmeti, Python/Perl/Ruby bağlayıcıları ve modülmd kapalı.
* [ ] **F6-03 NoxOS uzak depo yapılandırması (P0-08).** Depo `https://depo.velnoxy.lol/rolling/$basearch/{core,desktop,apps}/` adresinde, Cloudflare R2 üzerinde barınır (`velnoxy.lol` DNS'i Cloudflare'de; tek seviyeli alt alan adı ücretsiz sertifikayla kapsanır).
  * [x] Adres kararı ve istemci yapılandırması: `configs/etc/yum.repos.d/noxos.repo` yeni adresi gösterir, her depoda `gpgcheck=1` ve `repo_gpgcheck=1` açık; `repo_manager.py` anahtar kimliği `NoxOS Package Signing <depo@velnoxy.lol>`. Kanıt: birim testleri (Y).
  * [x] R2 alanı (`depo`) ve `depo.velnoxy.lol` özel alan adı bağlantısı. Kanıt: CI, `repomd.xml` ve imzası üç depoda HTTPS 200, `Cache-Control: max-age=60`.
  * [x] Gerçek imzalama anahtarı kullanıcı tarafından üretildi: ed25519 birincil (yalnızca onaylama, parmak izi `73AE 77E2 8809 66B4 70E4  A759 9342 28F1 5E6A 4D48`, 2029-12-06'ya kadar) ve ed25519 imzalama alt anahtarı (`CA8DCBE76E07540A`, 2027-12-07'ye kadar). Genel anahtar `configs/etc/pki/rpm-gpg/RPM-GPG-KEY-noxos` olarak depoda ve `08-install-configs.sh` ile `/etc/pki/rpm-gpg/` altına kurulur. Kanıt: Y, `rpm` 4.19 anahtarı içe aktardı; aynı yapıdaki test anahtarının alt anahtarıyla imzalanan paket `rpm -K` ile doğrulandı.
  * [x] Anahtar yedekleri ve CI secret'ları: gizli anahtar, alt anahtar ve iptal sertifikası USB'de (çevrimdışı); Ubuntu'daki dışa aktarılmış kopyalar silindi; GitHub'da `NOXOS_SIGNING_KEY` ve `NOXOS_SIGNING_PASSPHRASE` tanımlı.
  * [ ] İkinci çevrimdışı yedek, alt anahtarın yıllık yenilenmesi ve anahtar değişimi politikası (T-05).
  * [x] CI yayın hattı (`.github/workflows/publish-repo.yml`): `packaging/rpm/specs/` altındaki paketler alt anahtarla imzalanır, `core`/`desktop`/`apps` `createrepo_c` ile indekslenir, her `repomd.xml` imzalanır ve R2'ye yüklenir (paketler → repodata → `repomd.xml`); PR'larda yükleme yapılmaz. Kanıt: CI koşusu 47874556022, temiz Fedora kabında `dnf5` `noxos-repos`'u `depo.velnoxy.lol`'den `gpgcheck`/`repo_gpgcheck` zorunluyken kurdu ve anahtarı (`0x5E6A4D48`) içe aktardı.
  * [ ] NoxOS'un kendi `dnf5`'iyle (VM) yayınlanan depodan kurulum; depoya temel sistem ve masaüstü paketlerinin girmesi (F6-06, Faz 7).
* [x] **F6-04 `nox` komut arayüzü (P0-07).** `nox --root` gerçek `dnf5` ile imzalı yerel depodan `install`, `list`, `info`, `search`, `update` ve `remove` yürütür; hedef kökte `dnf.conf` ve depo tanımı kullanılır. Salt okunur komutlar yetkisiz, değişiklik komutları `pkexec`/`sudo` ile çalışır. Kanıt: Y, BIOS+UEFI, `nox` kontrolü. Not: `nox` `dnf5`'e `-y` geçirmez; etkileşimsiz kullanımda hedef kökün `dnf.conf`'unda `assumeyes` gerekir.
* [x] **F6-05 İşlem bütünlüğü ve testleri (P1-08).**
  * [x] Bağımlılık çözümü (bağımlı paket kendiliğinden gelir), dosya çakışması reddi (mevcut dosya ezilmez), `%config(noreplace)` korunması ve `.rpmnew`, güncelleme, kaldırmada kullanılmayan bağımlılığın temizlenmesi, ana kökün (`--installroot` dışı) değişmemesi; hatalı paket imzası ve bozuk `repomd.xml` reddi (F6-02). Kanıt: Y, BIOS+UEFI, `dnftx` ve `dnf` kontrolleri.
  * [x] Eşzamanlı işlem: `%pre` betiği 15 sn bekleyen paketin kurulumu sürerken aynı köke ikinci `dnf5` işlemi başlatılır; ikisi de başarıyla biter ve iki paket de kurulu olur. Yarıda kesilen işlem: kurulum sırasında `dnf5` `SIGKILL` ile öldürülür; `rpm -qa` ve `rpm --rebuilddb` veritabanını açar, yeniden deneme paketi kurar. Kanıt: Y, BIOS+UEFI, `dnftx` kontrolü.
* [x] **F6-06 RPM bootstrap ve sahiplik geçişi.** `scripts/12-rpm-bootstrap.sh` ve `packaging/rpm/generate_bootstrap_specs.py` LFS, Faz 5 ve Faz 6 aşamalarından 188 paket üretir (yeniden derlemeler asıl paketin adını alır: `systemd-pam` → `systemd`), dosyaları kurulu kökten paketleyip `rpm -U --justdb` ile yalnızca veritabanına yazar; `AutoProv` açık (`libc.so.6()(64bit)` `glibc` tarafından sağlanır), `/etc` dosyaları `%config(noreplace)`, sistem önbellekleri ve hesap dosyaları hariç. Betik yeniden çalıştırılabilir. Kanıt: Y, BIOS+UEFI, `rpmdb` kontrolü (`rpm -qf`, `rpm -V`, `dnf5 repoquery --installed`).
* [ ] **F6-07 Flatpak grubu.**
  * [x] `flatpak` 1.18.6, `ostree` 2026.7, `bubblewrap` 0.13.1, `xdg-dbus-proxy` 0.1.9, `appstream` 1.0.6 (NoxOS yaması: `itstool` ve Docbook olmadan), `libxmlb`, `libyaml`, `json-glib`, `gdk-pixbuf` 2.42.12 (yalnızca PNG), `shared-mime-info` 2.4, `libseccomp`, `fuse3`, `pyparsing`; `flatpak` sistem yardımcısı kullanıcısı tarifte açılır. `bwrap` kullanıcı ad alanıyla korumalı alan açar. Kanıt: Y, BIOS+UEFI, `flatpak` kontrolü.
  * [ ] Flathub'ın NoxOS'ta eklenmesi ve uygulama listesi: VM testinde `dl.flathub.org`'a HTTPS bağlantısı kurulamadı (`FLATHUB_SKIPPED_NO_NETWORK`). Test bir koşuda DNS çözüp 443'te zaman aşımına uğradı, başka bir koşuda `zapret2` durdurulmuşken de DNS çözemedi; `zapret2` neden değil, QEMU TCG kullanıcı ağı (slirp) güvenilmez. Gerçek ağda (donanım ya da KVM) doğrulanacak. GPU/32-bit runtime kurulumu.
  * [ ] Wayland güvenlik bağlamı (`wayland_security_context`): Wayland gelince (Faz 7) `flatpak` yeniden derlenir.
* [x] **F6-08 Flathub betiği (P1-10).** `flathub.setup.sh` açık `--system`/`--user` kapsamı kullanır, `remote-add` çıkış kodunu korur; gerçek Flatpak 1.14.6 ile iki kapsam, yeniden çalıştırma, bağlantı kesintisi ve bozuk depo tanımı doğrulandı. Kanıt: Y (host Flatpak). **Kalan (Faz 6):** NoxOS'ta kurulan Flatpak'la tekrar, GPU/32-bit runtime (F6-07 sonrası).
* [ ] **F6-09 Evrensel paket katmanı.** `.deb` → `.rpm` köprüsü (`nox deb2rpm`), `podman` + `distrobox` ile AUR (`noxos-arch`) ve Debian `--sandbox` (`noxos-debian`), kullanıcı dizininde `.AppImage` yönetimi (`packaging/nox/universal.py`).
  * [x] Araç zinciri: LLVM/Clang 23.1.7 (X86+AMDGPU, paylaşımlı `libLLVM`), Rust 1.100.1 (`cargo`, `clippy`, `rustfmt`; sistem LLVM'i), Go 1.27.4 (1.26.11 ikilisiyle önyükleme). VM'de Rust ve Go programı derlenip taban işlemcide çalıştı. Kanıt: Y, BIOS+UEFI, `toolchain` kontrolü.
  * [x] Konteyner katmanı: `crun` 1.31, `conmon` 2.2.1, `fuse-overlayfs` 1.18, `passt`/`pasta` (`slirp4netns` yerine), `netavark` 2.1.0 (vendor kaynaklı, `protoc` yalnızca derleme için hazır ikili), `podman` 6.2.1, `distrobox` 1.8.2.6. Çekirdekte `BPF_SYSCALL` ve `CGROUP_BPF` açıldı (`crun` cgroup v2 aygıt denetimini eBPF ile yapar). VM'de imaj içe aktarılıp `podman run` çalıştı. Kanıt: Y, BIOS+UEFI, `podman` kontrolü.
  * [ ] `aardvark-dns` (konteyner ağında ad çözümü), ağlı konteyner ve imaj çekme testi.
  * [ ] `noxos-arch`/`noxos-debian` kutularının oluşturulması, `nox deb2rpm` ve `.AppImage` yönetiminin NoxOS'ta testi.
* [x] **F6-10 Paket mimarisi kararı (P0-03).** Paket sahipliği RPMDB'de, işlemler DNF5'te; temel sistem RPMDB'ye kayıtlı (F6-06), işlemler `dnftx` ve `nox` testleriyle doğrulandı. Eski `noxpkg/` prototipi kaldırıldı.

**Geçiş koşulu:** Temiz hedefte `nox` (`dnf5`) ile paket kurma, kaldırma, güncelleme ve sorgulama çalışır; yanlış imza/anahtar reddedilir ve hedef dışına yazma yapılmaz.

### Faz 7: Grafik Altyapı, Caelestia Shell (Hyprland) ve KDE Plasma

* [x] **Gelişmiş Toolchain:**
  * [x] `Python3`, `Meson` 1.12.1 (LFS 1.8.3'ten güncellendi; fontconfig 2.18 ≥ 1.11 ister), `Ninja` ve `CMake` 4.0.3 kurulu.
  * [x] `LLVM` / `Clang` 23.1.7, `Rustc` + `Cargo` 1.100.1 (Faz 6'da kuruldu); `bindgen` ve `cbindgen` Mesa NVK için eklendi.
* [x] **Temel Grafik Katmanı (Wayland):** Kanıt: Y, BIOS+UEFI, `graphics` kontrolü.
  * [x] `libdrm` 2.4.134 (Mesa ≥ 2.4.133 ister; Faz 7'de güncellendi), `libevdev`, `xkeyboard-config` (Faz 5). `libxkbcommon` Hyprland için ≥ 1.11 ister: Qt6 grubunda güncellenecek.
  * [x] `Wayland` 1.26.0, `Wayland-Protocols` 1.50, `libinput` 1.32.0, `seatd` 0.9.3, `Xwayland` 24.1.15, `pixman` 0.46.4, 30'a yakın X kütüphanesi, `libdisplay-info`, `hwdata`.
  * [x] `Mesa` 26.3.1: radeonsi, r600, iris, crocus, nouveau, zink, llvmpipe, virgl, svga; Vulkan radv, anv, hasvk, NVK, lavapipe, venus. `libglvnd`, `libepoxy`, Vulkan 1.4.363, SPIR-V araçları, `glslang`, `libva`. VM'de llvmpipe (OpenGL ES), lavapipe (Vulkan) ve GBM çalıştı. GPU'lu gerçek donanımda test açık.
  * [x] `Freetype` (Faz 5'te kuruldu).
  * [x] `Fontconfig` 2.18.4, `harfbuzz` 15.2.0, **Material Symbols Rounded**, **JetBrains Mono Nerd Font**, **Inter**, **Noto Sans**, **Space Grotesk**.
  * [x] Çekirdek: `amdgpu`, `radeon`, `i915`, `xe`, `nouveau`, `bochs`, `qxl`, `vmwgfx` modül olarak; `linux-firmware` GPU alt kümesi (radeon, xe, NVIDIA GSP) eklendi.
* [x] **Qt6 Ekosistemi (Ortak Motor):** Qt 6.12.1; KDE'nin de isteyeceği özelliklerle derlendi (D-Bus, ICU, SQLite, OpenSSL, Vulkan, XCB, Wayland). Kanıt: Y, BIOS+UEFI, `qt` kontrolü (ekransız QML uygulaması).
  * [x] `qt6-base`, `qt6-declarative` (QML), `qt6-wayland`, `qt6-svg`, `qt6-shadertools`, `qt6-imageformats`; ICU 79.1, libjpeg-turbo, libwebp, libtiff, lcms2, `libxkbcommon` 1.13.3.
* [ ] **Birincil Ortam — Hyprland + Caelestia Shell:**
  * [x] `Hyprland` 0.57.2 + `hyprutils`, `aquamarine`, `hyprlang`, `hyprcursor`, `hyprgraphics`, `hyprwire`, `hyprland-protocols`, `hyprwayland-scanner`. Hyprland 0.57 yalnızca Lua yapılandırması okur: `configs/hyprland/hyprland.lua` yazıldı (eski `hyprland.conf` kaldırıldı). GCC 15 libstdc++ için iki kaynak yaması (`ranges::starts_with`, `string::subview`). Kanıt: Y, `desktop` kontrolü ve canlı ISO açılışı (BIOS+UEFI, KVM): `start-hyprland` → Hyprland oturum açar.
  * [x] **Quickshell:** C++ & Qt6/QML tabanlı fluid masaüstü motoru (ana dalın 9b0f339b sürümü: Caelestia'nın sabitlediği eski commit Qt 6.12'nin moc denetimiyle derlenmiyor). Kanıt: Y, `desktop` kontrolü.
  * [x] **Caelestia Shell (`caelestia-shell`) 2.5.0** derlendi ve QML modülleri (`Caelestia`, `M3Shapes`) yüklendi; `caelestia-cli` 1.1.3 (Pillow, materialyoucolor saf Python), `libqalculate`, `aubio`, `libcava`, `lm-sensors`, `ddcutil`. Bütünleşik hap bar, morphing kontrol merkezi, ses/ışık kaydırıcıları, hava durumu, medya çalar. Kanıt: Y, canlı ISO'da çubuk, saat, durum simgeleri, başlatıcı (Super), oturum menüsü (Super+X) ekran görüntüsüyle doğrulandı; Super+Enter kitty açar. **Açık:** gerçek GPU'da test, `noxos-logo` simgesi, ses/ağ/Bluetooth işlevleri, tema kalıcılığı.
  * [ ] **Matugen:** Duvar kağıdından anlık Material 3 renk paleti üreten Rust aracı.
  * [ ] **SWWW:** GPU destekli pürüzsüz dalgalı duvar kağıdı motoru.
  * [ ] **Caelestia Ekosistemi:** `playerctl`, `socat`, `jq`, `cliphist` (Super+V), duvar kağıdı değiştirici (Super+W), güç menüsü (Super+X), scratchpad (Super+S).
  * [ ] **Terminal UX:** `Kitty` + `Starship` Material You Prompt + `Fastfetch` NoxOS ASCII + `eza` + `bat` + `zoxide`.
  * [ ] **Klasik Uygulamalar:** `Thunar`, `Yazi`, `Neovim`, `Grim` + `Slurp` + `Swappy`, `MPV`, `Hyprlock`, varsayılan tarayıcı olarak `Helium` (Firefox'un yerine; manifest ve `mimeapps.list` güncel, derleme tarifi açık).
    * Gerçek donanım testi (Lenovo 82XV, 9 Aralık 2026): başlatıcıda yalnızca `kitty` gerçekten açılıyor (`vim` terminalde; `gvim`, `firewall-config`, `noxos-welcome` bağımlılık eksikliğiyle açılmaz, `noxos-install` kurucu olmadığı için). Bu grup ilk kullanılabilir ISO için gerekli. Önerilen sıra: Thunar, `Helium` (tarayıcı, ilk öncelik), mpv, metin düzenleyici, ses/ağ/Bluetooth araçları. Ayrıca `hyprland-guiutils` eksik (Hyprland uyarı çubuğu gösteriyor).
  * [ ] `xdg-desktop-portal` + `xdg-desktop-portal-hyprland`.
  * [ ] Polkit ajanı: `configs/hyprland/hyprland.conf` önce `polkit-kde-authentication-agent-1`'i deniyor; Plasma ertelendiği için doğrudan `hyprpolkitagent` kullanılsın.
* [ ] **F7-UPD Masaüstü güncelleme bileşeni (Caelestia). İlk test ISO'sundan sonraya ertelendi (bkz. Bölüm 3, ISO önceliği).** Bugün güncelleme yalnızca komut satırında (`nox update`, `--all-backends` ile Flatpak ve AUR kutusu); çubukta gösterge, bildirim ve tek tıkla güncelleme yok. Tahmini iş: 1–2 gün, derleme gerektirmez.
  * [ ] Arka plan denetimi: yetkisiz kullanıcı servisi + zamanlayıcı `dnf5 check-upgrade` ve `flatpak remote-ls --updates` sonucunu bir durum dosyasına yazar. Yetki istemez, yalnızca okur; ağ yokken sessizce atlar.
  * [ ] Tek tıkla güncelleme: `pkexec nox update --all-backends`, ilerleme penceresi ve polkit kuralı. Yetki yalnızca kullanıcı "güncelle" dediğinde istenir.
  * [ ] Offline güncelleme: çekirdek, `glibc`, `systemd` gibi kritik paketlerde dnf5 offline eklentisiyle "yeniden başlatınca uygula" (paketler çalışan sistemin dışında kurulur; K-11 yarım güncelleme riskini azaltır). Kanıt: VM'de yeniden başlatmalı test.
  * [ ] Caelestia çubuk modülü: bekleyen güncelleme sayısı, yeni güncelleme bildirimi ve tıklama davranışı. Caelestia dosyalarını yamamak yerine ayrı QML bileşeni olarak eklensin (upstream güncellemeleriyle çakışmasın).
  * [ ] Kabul: güncelleme yokken gösterge gizli; güncelleme varken sayı doğru; iptal edilen yetkide değişiklik yok; offline güncelleme sonrası sistem açılır ve sürüm yükselmiştir.
* [ ] **Grafik Uygulama Mağazası:**
  * [ ] **KDE Discover (`plasma-discover`):** Kirigami Qt6 tabanlı, Material 3 kart stili, Flathub + DNF5 birleşik desteği.
  * [ ] Discover için KF6 alt kümesi (Kirigami ve bağımlılıkları), PackageKit ve DNF arka ucu.
* [ ] **İkincil Ortam — KDE Plasma 6 (ilk sürümden sonraya ertelendi, bkz. Bölüm 3):**
  * [ ] `KDE Frameworks 6 (KF6)` tamamı + `Plasma Desktop` (KWin, Dolphin, Kate, Konsole).
  * [ ] `xdg-desktop-portal-kde`.
* [ ] **Giriş Yöneticisi (Display Manager):**
  * [ ] `SDDM` (Wayland modunda, Caelestia / Material You temalı).

* [ ] **Profil ve kullanıcı dağıtımı:** Paket profilleri, Wayland session dosyaları, SDDM/live autologin, `/etc/skel`, portal seçimi, polkit agent ve servis etkinleştirme tanımlansın. Live autologin ayarları kurulu sisteme taşınmasın.
* [ ] **Caelestia sözleşmesi:** Sabitlenen kaynak sürümündeki QML yolları/CLI çağrıları ile Hyprland sözdizimi doğrulansın; eksik launcher/pano/güç menüsü bağımlılıkları tariflere eklensin.
* [ ] **Tema ve terminal kabulü:** Varsayılan duvar kağıdı, Matugen şablonları, tema kalıcılığı, Kitty'nin kullanıcı kabuk başlangıcı, Starship palette'i, fontlar ve NoxOS Fastfetch logosu yeni kullanıcıda test edilsin.
* [ ] **Discover backend'i:** Flatpak ve DNF/RPM ile uyumlu PackageKit arka ucu, yetkilendirme ve gerçek işlem sonuçları doğrulansın.
* [ ] **Kısayol envanteri:** Çakışmalar giderilsin; Welcome rehberi ve masaüstü profilinin gerçek davranışı eşleşsin (Plasma profili ertelendi).

**Geçiş koşulu:** İnternet olmadan Hyprland + Caelestia profili açılır (Plasma profili ertelendi); panel, launcher, pano, ses/parlaklık, güç menüsü, portal, yetkilendirme ve Discover işlemleri test edilir. Eksik executable/QML yolu veya yalnız renk dosyası şablonu varsa özellik tamamlandı işaretlenmez.

### Faz 8: Kurulum Sihirbazı (Installer) ve Canlı İmaj (Live ISO)

Minimal rootfs/ISO doğrulaması masaüstü paketlerinin tamamlanmasını beklememeli: Faz 5 sonrasında konsol imajı ile bu fazın üretim yolu erken sınanır; masaüstü ve kurucu kabulü daha sonra eklenir.

* [ ] **Canlı Sistem (Live Initramfs) Mimarisi:**
  * [ ] CPU mikrokod entegrasyonu (erken önyükleme katmanı; F8-03). Mikrokod dosyaları Faz 5'te kuruldu.
  * [x] USB/CD cihazını etiketle (`LABEL=NOXOS_LIVE`) bulma (`live-init.sh` `findfs`, GRUB `search --label`). Kanıt: Y, test ISO'su canlı köke ulaştı.
  * [x] `filesystem.squashfs` dosyasının `loop` üzerinden bağlanması. Kanıt: Y, QEMU SeaBIOS+OVMF (`NOXOS_SYSTEMD_LIVE_OK`, P0-05).
  * [x] RAM üzerinde `tmpfs` + `overlayfs` montajı. Kanıt: Y, OverlayFS'e yazıldı.
  * [x] `switch_root` ile canlı ortama geçiş (Y: `systemd`'ye geçti, iki farklı makine kimliği üretildi).
  * [ ] SDDM üzerinden `noxos` kullanıcısının Hyprland canlı oturumuna otomatik girişi.
* [ ] **Live masaüstü ve kurucu açılış akışı:**
  * [ ] Live ISO önce kullanılabilir Hyprland masaüstünü açsın; kurucu masaüstü, kullanıcı D-Bus oturumu ve yetkilendirme aracı hazır olduktan sonra otomatik gösterilsin.
  * [ ] Kurucu canlı oturum başlangıcında bir kez açılsın; kullanıcı kapatırsa zorla yeniden açılmasın ve Hyprland oturumu açık kalsın.
  * [ ] Masaüstünde görünür bir "NoxOS'u Kur" kısayolu ve uygulama menüsünde aynı kurucuyu açan giriş bulunsun. Hyprland'ın kendisi masaüstü simgesi sağlamadığı için kısayol canlı kabukta ayrıca gösterilsin.
  * [ ] Kısayol mevcut kurucu açıksa o pencereye odaklansın; kapalıysa yeniden başlatsın. Canlı kullanıcı yalnız gerekli kurulum işlemlerinde yetkilendirilsin.
  * [ ] Live ortam Hyprland olarak kalsın; kurucudaki Caelestia/Plasma seçimi kurulacak sistemin profilini belirlesin.
  * [ ] Kurucu autostart'ı ve canlı kurulum kısayolu kurulu sisteme taşınmasın; kurulum sonrası Welcome akışı ayrı çalışsın.
* [ ] **Grafik NoxOS Kurucusu (K-01 altyapı kararı):**
  * [ ] Mevcut `installer/noxos-installer.py` taslağının seçilen altyapıya geçiş veya yerini bırakma kapsamı tanımlansın.
  * [ ] Disk seçimi, önce/sonra görünümü ve GPT/ESP/root + LUKS2 şifreleme düzeni K-03, K-04 ve O-01 ile; dual-boot korumaları K-05 ile uygulansın.
  * [ ] Masaüstü Seçimi: Caelestia Edition (Varsayılan) vs Plasma Edition (Plasma ertelendi; ilk sürümde seçim adımı yok) + Zapret2 16 profil seçimi (`shellprocess@zapret2`).
  * [ ] DNF5 ve Flatpak hazır paket/profil önbelleğinin kopyalanması.
  * [ ] Kullanıcı oluşturma, K-10 root/sudo politikası, dil/klavye/saat dilimi ve GRUB kurulumu.
  * [ ] Türkçe/erişilebilirlik ve günlük gizliliği K-02, K-06, K-08 kapsamında; başarı/yeniden başlatma K-09 kapsamında doğrulansın.
* [ ] **NoxOS Welcome Uygulaması (`installer/noxos-welcome.py`):**
  * [ ] İlk açılışta güncelleme kontrolü (F7-UPD arka plan denetimini kullanır), tek tıkla Flathub yazılım kurulumu ve kısayol rehberi.
* [ ] **Önyüklenebilir ISO Üretimi:**
  * [x] `mksquashfs` ile kök sistemin sıkıştırılması (`zstd`). Kanıt: Y.
  * [x] GRUB EFI (`bootx64.efi` + `efiboot.img`) ve BIOS MBR hibrit önyükleme yapılandırması. Kanıt: Y, `iso/build-iso.sh` (P0-05).
  * [x] `xorriso` ile imajın paketlenmesi (Y: `noxos-systemd-test.iso` 1.5 GB, SHA-256 doğrulamalı).
  * [ ] Masaüstü içeren `NoxOS-1.0-x86_64.iso`.
* [ ] **CI/CD Pipeline (`.github/workflows/build-iso.yml`, ağır derleme için `build-system.yml`):**
  * [ ] `build-system.yml` (elle başlatılır): toolchain, LFS temel sistemi, Faz 5 paketleri, kernel, QEMU servis testi, initramfs/squashfs ve ISO paketlemesini aşamalı işlerle çalıştırır.
    * [x] İş akışı yazıldı; UID çakışması ve `ftp.gnu.org` zaman aşımı (`fetch-sources.sh`) giderildi.
    * [ ] Uçtan uca başarılı koşu (H-02) ve Faz 6 işlerinin iş akışına eklenmesi.
  * [ ] GitHub Actions üzerinde otomatik doğrulama, derleme ve ISO üretimi.
  * [ ] Her shell dosyası ayrı syntax/lint kontrolünden geçsin; `bash -n scripts/*.sh` tüm dosyaları ayrı ayrı doğrulamaz. Live-init ve kullanıcı configleri de kapsansın.
  * [ ] Paket API/host izolasyonu testleri, kernel/rootfs/initramfs/ISO build çıktıları ve VM boot testleri ayrı işler ve bağımlılıklar olarak tanımlansın.
  * [ ] Başarıda ISO, checksum, kaynak/paket manifesti ve test günlükleri artifact olarak saklansın; başarısızlıkta yayın yapılmasın.
* [ ] **Kurucu işlem motoru:** Preflight/dry-run, canlı medya ve bağlı diskleri dışlama, kapasite/aygıt kimliği kontrolü, gerçek bölümleme/kopyalama, fstab/saat dilimi, kullanıcı/parola işlemleri, profil/depo kurulumu ve bootloader doğrulaması eklensin.
* [ ] **Hata ve iptal güvenliği:** Onay veya preflight geçmeden diske yazılmasın; parolalar gizli/tekrarlı alınsın ve `.strip()` ile değiştirilmesin. Yarım kalan işte açık hata sonucu, kontrollü unmount ve yeniden deneme sağlansın. Güvenli iptal noktaları, geri alınamayan yazmalar ve güç kesintisinden kurtarma K-14 kapsamında tanımlansın.
* [ ] **Live oturum ayrımı:** `noxos` hesabı, offline paket/profil önbelleği, SDDM session/autologin ve canlı root mount devri oluşturulsun; kurulu sistem canlıya özel erişim ayarlarını miras almasın. K-13 imaj sonlandırmasıyla geçici/live veriler temizlensin ve kurulu sistem kimlikleri benzersiz oluşturulsun.
* [ ] **Welcome ilk açılışı:** Profil duyarlı autostart/kayıt ve tekrar gösterme tercihi; offline, yetki, iptal, başarısız komut ve eksik araç durumları test edilsin.

**Geçiş koşulu:** Live ISO QEMU/OVMF ve SeaBIOS altında açılır. Kurucu yalnız ayrı sanal disklerde doğrulanır; kurulan disk USB/ISO olmadan seçilen boot modunda açılır. Dual-boot'ta mevcut sistem ve NoxOS açılır; EFI/boot girdileri korunur. Türkçe, erişilebilirlik, disk ön kontrolü ve başarı/yeniden başlatma akışları geçer. Simülasyon mesajları veya dosyanın bulunması kurulum başarı kanıtı sayılmaz.

### Faz 9: Doğrulama Matrisi ve Yayın Bakımı

* [ ] **Boot matrisi:** Minimal/masaüstü ISO, UEFI/BIOS live boot, kernel/initramfs uyumu, medya/rootfs bulunamaması, bozuk SquashFS ve kontrollü hata kabuğu.
* [ ] **Live açılış matrisi:** Hyprland otomatik girişi, masaüstü hazır olduktan sonra kurucunun tek kez açılması, kapatınca masaüstünün kullanılabilir kalması, kısayoldan yeniden açma ve açık kurucuya odaklanma. Oturum yeniden başladığında autostart tekrar çalışsın; kurulu sistemde live kurucu autostart'ı bulunmasın.
* [ ] **Windows yanına kurulum matrisi (O-05):** OVMF + Windows imajında küçültme, BitLocker/Fast Startup reddi, EFI'nin korunması, çift açılış, Secure Boot açıkken MOK kaydı ve kernel güncellemesi sonrası iki sistemin açılması.
* [ ] **Kurulum matrisi:** Her profil, bölümleme modu, desteklenen dosya sistemi ve boot modu; onay reddi, geçersiz/bağlı/canlı disk, yetersiz alan, işlem hatası ve USB olmadan ilk boot. Dual-boot'ta Windows/Linux ve NoxOS açılışı, EFI/boot girdilerinin korunması, BitLocker/hibernation kısıtları ve bölüm değişikliği önizlemesi ayrıca test edilsin.
* [ ] **Türkçe ve erişilebilirlik matrisi:** Kurucu, Welcome ve canlı kısayolda dil/katalog kapsamı, Türkçe Q/F, tarih/sayı biçimleri, hata/fallback metinleri, klavye/ekran okuyucu, HiDPI/metin ölçekleme ve kontrast K-02/K-06 kapsamında doğrulansın.
* [ ] **Hesap, günlük ve bitiş matrisi:** K-08/K-09/K-10 kapsamında gizli verilerin loglara düşmemesi, günlük erişimi/dışa aktarımı, root/sudo yetkileri, başarı doğrulaması, masaüstünde kalma ve güvenli yeniden başlatma/USB bildirimi sınansın.
* [ ] **Opsiyonel boot/kurtarma matrisi:** Dahil edilen O-01/O-02/O-03/O-04 ve **Secure Boot** için şifreli boot/swap ve yanlış parola (LUKS2), salt okunur kurtarma/onarım onayı (`noxos.rescue=1`), GPU fallback'i (`noxos.safe_graphics=1`), bozuk/okunamayan medya denetimi (`noxos.verify=1`) ve OVMF Secure Boot imzalı açılış testi uygulansın.
* [ ] **Zapret2 ve ağ servis matrisi:** `nfqws2` + `nftables` `NFQUEUE` kuralının 16 presetle (`Turk Telekom`..`Alternatif 8`) `zapret2.service` altında hatasız başlatılması, Calamares kurulum seçimi ve `nox zapret2` geçişleri doğrulansın.
* [ ] **Paket matrisi:** İmza/anahtar/hash hataları, offline depo, bağımlılık çözümü, config/dosya sahipliği, kesilen işlem, kurulum-kaldırma-güncelleme ve kernel güncellemesi sonrası yeniden boot.
* [ ] **Masaüstü matrisi:** İki profil, yeni kullanıcı, portal/polkit, ağ/DNS/saat, ses, pano, kısayollar, tema/duvar kağıdı kalıcılığı, font/terminal ve Welcome hata durumları.
* [ ] **Donanım matrisi:** Desteklenen Intel/AMD/NVIDIA profilleri, firmware/mikrokod, GPU runtime, suspend/resume, güç, ses, ağ ve dosya sistemi birlikte çalışabilirliği. Test edilmeyen cihazlar desteklenmiş olarak ilan edilmesin.
* [ ] **Plymouth matrisi:** Gerçek initramfs boot'unda görünüm, ilerleme/quit, çözünürlük değişimi ve metin fallback'i; tarayıcı önizlemesinden ayrı test kaydı.
* [ ] **Yayın girdileri:** Kaynak/paket listesi, sürümler, hash'ler, yamalar, lisanslar, imzalar, build ortamı ve yeniden üretilebilirlik sınırları kaydedilsin. Repo ve artifact yayın işlemleri ayrıca onaylansın.
* [ ] **İmaj ve kesinti matrisi:** K-13 kapsamında aynı imajdan iki kurulumun kimlik/varsa SSH anahtarları farklı olsun ve gizli/geçici veriler dağıtılmasın. K-14 kapsamında iptal ve güç kesintisi güvenli noktalarda test edilsin; geri alınamayan yazmalar sonrası durum ve kurtarma yönlendirmesi doğru olsun.
* [ ] **Bakım ve kurtarma:** Anahtar değişimi, depo kanalı, yükseltme/kurtarma, modül yeniden derleme ve initramfs yenileme akışları için test ve sorumluluk tanımlansın. K-15 güvenlik bildirimi, acil yama ve destek süresi politikası ayrıca doğrulansın.
* [ ] **Görev izlenebilirliği:** K-16 kapsamında öncelik/faz tekrarları eşlensin; her tamamlandı kaydı tek görev kimliğine, güncel kabul testine ve kanıtına bağlı olsun.
* [ ] **Durum doğruluğu:** README/dizin ağacı/roadmap hedef, prototip ve doğrulanmış özelliği ayırsın; RAM/FPS ölçümü ve destek iddiaları kullanılan cihaz, ortam ve araçlarla kayıtlı olsun. K-07 minimum gereksinimleri, K-12 yayın kapsamı ve ertelenen O-01/O-02/O-03/O-04 seçenekleri açıkça belirtilsin.

**Yayın koşulu:** Zorunlu test matrisi geçmeden release etiketi veya dağıtılabilir ISO yayınlanmaz. Kalan destek sınırları ve bilinen sorunlar açıkça belirtilir.

## 5. Çapraz gereksinimler ve kararlar

Bu bölüm tek bir faza ait olmayan gereksinimleri tutar. Her maddenin kimliği korunmuştur; uygulama maddeleri ilgili fazlardan bu kimliklere başvurur. Plana eklenmeleri uygulandıkları anlamına gelmez.

### 5.1 Gereksinimler ve alınması gereken kararlar

* [ ] **K-01 Kurucu altyapısı:** NoxOS grafik kurucusu için Calamares seçildi. Qt6 yığını iki hedef masaüstüyle ortak, KPMcore tabanlı bölümleme ve rootfs kopyalama modülleri ISO mimarisine uyuyor. Anaconda'nın Blivet/Kickstart yığını ek entegrasyon gerektiriyor. Özel motorun disk işlemleri, geri dönüş ve çeviri akışları ayrıca yazılmalıydı. Sürüm ve paket grafiği, markalama, DNF5 profil kurulumu, initramfs/GRUB ve disk güvenliği kabulü açık. Python önizlemesi geliştirme tanılaması olarak kalır. [Calamares modülleri](https://github.com/calamares/calamares/blob/calamares/src/modules/README.md) · [Anaconda mimarisi](https://rhinstaller.github.io/anaconda-addon-development-guide/sect-anaconda-addon-architecture.html)
  * [x] Karar: Calamares seçildi.
  * [ ] Sürüm ve paket grafiği, markalama, DNF5 profil kurulumu, initramfs/GRUB ve disk güvenliği kabulü.
* [ ] **K-02 Türkçe kapsamı:** Kurucu, Welcome, canlı oturum, masaüstü ve NoxOS'a özel yardım/hata metinleri için çeviri envanteri oluştur. Seçilen bileşenlerin Türkçe katalogları, `tr_TR.UTF-8`, Türkçe Q/F klavye, tarih/sayı biçimleri, fontlar ve offline dil paketleri tanımlansın. Çeviri eksiklerinde fallback açık olsun; tam Türkçe desteği ancak ekran ve hata akışları test edilince ilan edilsin.
* [ ] **K-03 Disk seçim ekranı:** Aygıt yolu, model, kapasite, mevcut bölümler ve işletim sistemi bilgileri gösterilsin. Canlı medya, bağlı/kullanımda diskler ve yetersiz alan ön kontrolde ele alınsın; seçilen disk kimliği yazma öncesinde yeniden doğrulansın. Bölüm planı önce/sonra görünümüyle ve silinecek verileri açıkça belirten onayla sunulsun.
* [ ] **K-04 Bölümleme modları:** Mevcut sistemin yanına kur, seçilen bölümü değiştir, tüm diski kullan ve elle bölümle seçenekleri için desteklenen dosya sistemleri, mount noktaları, EFI/boot/swap kuralları tanımlansın. Uygun olmayan aygıt veya dosya sisteminde seçenek açıklamayla devre dışı olsun; bölüm küçültme ancak desteklenen ve doğrulanmış koşullarda önerilsin.
* [ ] **K-05 Dual-boot koruması:** Windows/Linux algılama, boş alan kullanımı, BitLocker ve hibernation/Fast Startup denetimi tanımlansın. Riskli durumda kurucu korumaları otomatik aşmasın; kullanıcıya gerekli hazırlık açıklansın. Mevcut EFI bölümünün biçimlendirilmemesi, Windows Boot Manager ve diğer boot girdilerinin korunması, yeni NoxOS girdisi ve boot sırası politikası açık olsun. Kabul testi, kurulum ve sonraki güncelleme sonrasında iki sistemin de ayrı ayrı açılmasıdır.
* [ ] **K-06 Erişilebilirlik:** Kurucu, Welcome ve canlı kurulum kısayolunda klavye ile tam kullanım, görünür odak, ekran okuyucu, metin ölçekleme ve kontrast testleri tanımlansın. Hata ve silme uyarıları yalnız renkle anlatılmasın; küçük ekran/HiDPI görünümünde seçim ve onay kontrolleri erişilebilir kalsın.
* [ ] **K-07 Minimum sistem gereksinimleri:** Live Hyprland, kurulu Caelestia/Plasma ve derleme ortamı için ayrı RAM, disk/boş alan, CPU ve grafik gereksinimleri ölçülsün. Offline profil/paketlerin alanı ve RAM overlay sınırı hesaba katılsın; kurucu eşikleri test sonuçlarından türetsin. Ölçüm yapılmadan sayısal minimum veya RAM/FPS iddiası yayınlanmasın.
* [ ] **K-08 Günlük gizliliği:** Parola, şifreleme sırrı, anahtar/token ve benzeri gizli bilgiler günlüğe veya komut satırına yazılmasın. Kurulum günlüğünün erişim izinleri, saklama/temizleme süresi ve dışa aktarım yeri tanımlansın; kullanıcı onayıyla paylaşılacak günlüklerde kişisel bilgiler ve aygıt kimlikleri ayıklansın. Hata raporu kendiliğinden dış servise gönderilmesin.
* [ ] **K-09 Kurulum bitişi:** Kopyalama, hesaplar, yapılandırma ve bootloader adımları doğrulanmadan başarı ekranı gösterilmesin. Başarıdan sonra masaüstünde kal ve yeniden başlat seçenekleri sunulsun. Güvenli unmount/senkronizasyon ve uygun aşamada USB çıkarma bildirimi tanımlansın; yazma sürerken medyayı çıkarması istenmesin. Başarısız kurulumda hata ve günlük erişimi açıkça gösterilsin.

### 5.2 Mevcut genel maddelerde netleştirilecek ayrıntılar

* [ ] **K-10 Root/sudo politikası:** İlk kullanıcının yönetici yetkisi, root hesabının kilitli/parolalı durumu, sudo/polkit kuralları ve parola kabul koşulları kararlaştırılsın. Live oturumda kurulum için gereken yetki, kurulu sistemden ayrı olsun. Gizli/tekrarlı giriş, boş veya uyuşmayan parola, yetkisiz işlem ve live ayrıcalıklarının kurulu sisteme taşınmaması test edilsin.
* [ ] **K-11 Kurtarma kapsamı:** Genel kurtarma hedefini, eski kernel seçimi, bootloader onarımı, dosya sistemi tanılama ve yarım güncellemeden kurtarma senaryolarına ayır. Hangi araçların gerekli olduğu ve değişiklik öncesi kullanıcı onayı tanımlansın; bozuk sistemi otomatik olarak biçimlendiren veya kontrolsüz yazan akış olmasın. Ayrı live kurtarma modu O-02 ile kararlaştırılır.
* [ ] **K-12 İlk sürüm ve bakım sahipliği:** İlk yayının zorunlu özelliklerini, sonraya bırakılan seçenekleri, desteklenen profil/donanımları ve bilinen sorunları yaz. Her teslimatın test/yayın sorumlusu, sürüm/depo kanalı ve güncelleme-kurtarma bakımı tanımlansın. Zorunlu kabul testi geçmeyen özellik release kapsamına tamamlanmış olarak alınmasın.
* [ ] **K-13 İmaj temizliği ve benzersiz kimlik:** ISO/kurulu rootfs için sonlandırma adımı tanımla; live oturum günlükleri, geçici/runtime dosyaları ve derleme ortamına ait gizli veriler dağıtılmasın. `machine-id` ve varsa SSH sunucu anahtarlarının her kurulumda benzersiz oluşturulma zamanı belirlensin; aynı imajdan kurulan makineler ortak kimlik veya anahtar taşımamalı. İşlem yalnız belirlenmiş staging/hedef kökünde yapılsın. Kabul testi, aynı imajdan iki ayrı sanal diske kurulumda farklı kimlikler, varsa farklı sunucu anahtarları ve dağıtılmaması gereken verilerin yokluğudur.
* [ ] **K-14 Kurulum iptali ve güç kesintisi:** İşlem motorunda yazma öncesi ve geri alınamayan bölümleme/biçimlendirme aşamaları ayrıştırılsın. İptal yalnız tanımlı güvenli noktalarda yürütülsün; diske yazıldıktan sonra eski verilerin otomatik geri getirileceği vaat edilmesin. Elektrik kesilmesi veya işlem hatasında kalan durumun tanınması, kontrollü temizleme ve tekrar kurulum/kurtarma yönlendirmesi tanımlansın. Kabul testi, kopyalama/bootloader gibi aşamalarda kesinti ve her iptal sınırının ayrı sanal disklerde denenmesi; yanlış başarı mesajı ve kontrolsüz ek yazma olmamasıdır.
* [ ] **K-15 Güvenlik bakımı ve destek süresi:** Paket güvenlik açığı/CVE takibi, sorumlu kişi/rol, önem derecesine göre değerlendirme ve acil yama süreci tanımlansın. Düzeltilmiş paket test/imza kapılarından geçsin; etkilenen sürümler ve güncelleme/kurtarma yolu duyurulsun. Sürüm/depo kanallarının destek süresi ve desteğin sona erme politikası açıklansın; ölçülmemiş müdahale süresi taahhüdü verilmesin. Kabul testi, örnek bir güvenlik bildiriminin değerlendirmeden imzalı güncellemeye ve kullanıcı duyurusuna kadar izlenebilmesidir.
* [ ] **K-16 Tek görev ve kanıt kaydı:** Her uygulama işi tek kanonik kimlik, durum, bağımlılık, sorumlu ve kabul testi/kanıt kaydı taşısın; fazlar aynı işi yeniden tamamlandı işaretlemek yerine bu kayda referans versin. Test başarısızsa bağlı tamamlanma kaydı yeniden açılsın.
  * [x] V5.0'da her iş tek kimlik (`F5-04`) ve eski kimlik eşlemesiyle (7. bölüm) yazıldı.
  * [ ] Eşlemenin yeni işler eklenirken korunması; sorumlu alanı.

### 5.3 Kapsam kararı onaylanan ek özellikler (İlk sürümde dahil)

Aşağıdaki seçenekler için kullanıcı onayıyla **ilk sürüme dahil etme** kararı kaydedildi; her biri kendi bağımlılıkları ve kabul testleriyle uygulanır.

* [ ] **O-01 LUKS2 şifreleme kararı (Dahil):** `cryptsetup` ve `lvm2`/`dm-crypt`, kernel desteği (`CONFIG_DM_CRYPT`, AES/XTS), Calamares `enableLuksAutomatedPartitioning: true`, initramfs kilit açma, `crypttab`/`fstab`, şifreli root/swap ve hibernation kapsamı birlikte uygulanır. Yanlış parola, yeniden boot, güncelleme ve kurtarma testleri yapılır; şifreleme sırrı loglara yazılmaz.
* [ ] **O-02 Live kurtarma modu kararı (Dahil):** GRUB `NoxOS Live (Rescue Mode)` (`noxos.rescue=1 systemd.unit=rescue.target`) üzerinden açılır; tanılama araçları, mevcut disklerin varsayılan salt okunur erişimi ve onarım için açık onay uygulanır. Kurucu otomatik açılışı bu modda çalışmaz; bootloader ve dosya sistemi onarımı ayrı sanal disklerde test edilir.
* [ ] **O-03 Güvenli grafik modu kararı (Dahil):** GRUB `NoxOS Live (Safe Graphics)` (`noxos.safe_graphics=1`) üzerinden sorunlu GPU için test edilmiş `DRM_SIMPLEDRM` / alternatif oturum akışı sağlanır. `nomodeset` tek başına Hyprland uyumluluk çözümü kabul edilmez; DRM/KMS ihtiyacı dikkate alınır ve desteklenmeyen GPU'da anlaşılır tanılama sunulur.
* [ ] **O-04 Boot sırasında medya bütünlüğü kararı (Dahil):** ISO içinde `live/filesystem.sha256` manifesti ve GRUB `Verify Media Integrity` (`noxos.verify=1`) girdisi bulunur; `iso/live-init.sh` SquashFS montajı öncesi `sha256sum -c` kontrolü yapar ve bozuk medyada kurtarma kabuğuna düşer. Bütünlük kontrolü ile GPG/Secure Boot imzasının kaynağı doğrulaması ayrı doğrulanır.
* [ ] **O-05 Windows yanına kurulum kararı (Dahil):** Kurucuda "Windows'un yanına kur" ayrı ve varsayılan öneri olarak sunulur. Calamares/KPMcore mevcut NTFS bölümünü `ntfs-3g` araçlarıyla (`ntfsresize`) küçültür, boşalan alana NoxOS (ve istenirse LUKS2) kurar. Mevcut EFI Sistem Bölümü biçimlendirilmez; Windows Boot Manager korunur, GRUB `os-prober` ile Windows girdisini bulur ve NoxOS girdisi boot sırasına eklenir. Kurucu BitLocker, Fast Startup/hibernation ve kirli NTFS durumunu algılarsa küçültmeyi reddeder ve kullanıcıya Windows tarafında yapılacak hazırlığı açıklar. Küçültme öncesi yedek uyarısı ve değişikliğin önizlemesi (önce/sonra bölüm haritası) zorunludur. Secure Boot açıkken `shim`/MOK kaydı Windows önyüklemesini bozmamalıdır. Kabul testi: OVMF altında gerçek bir Windows imajıyla kurulum, ardından hem Windows'un hem NoxOS'un ayrı ayrı açılması, kernel güncellemesi sonrası da tekrar. Bağımlılıklar: K-03, K-04, K-05, O-01, Secure Boot.

## 6. Bilinen sorunlar ve öneriler

### Hatalar

* [x] **H-01 Faz 5 VM testi `nft` SIGILL.** Neden: GMP derleme makinesinin işlemcisine (BMI2/ADX) göre derlenmişti. `05-prepare-final-system.sh` GMP tarifine `--host=none-linux-gnu` ekler. Aynı sınıftan ikinci hata `libffi`'de çıktı (`--with-gcc-arch=native` AVX üretiyordu, NetworkManager SIGILL verdi): tarif `x86-64` ile jenerik derlenir. Üçüncü hata test betiğindeydi (`mkfs.exfat -V` sıfır olmayan kodla çıkıyor). Kanıt: Y, BIOS+UEFI.
* [ ] **H-02 `build-system.yml` uçtan uca doğrulanmadı.** UID çakışması düzeltildi, kaynak indirme `fetch-sources.sh` ile (kısa zaman aşımı, yeniden deneme, `ftpmirror.gnu.org`/`mirrors.kernel.org` yedekleri, 20 dakika sınırı) sağlamlaştırıldı. Test edilmemiş varsayımlar: `docbook-xml`/`xsltproc`, runner disk alanı, 6 saatlik iş sınırı, artifact boyutu, KVM'siz QEMU süresi. Kabul: tüm işler tek koşuda başarıyla biter.
* [ ] **H-03 Faz 5 hedef kök kopyalama hatası.**
  * [x] `cp: cannot overwrite non-directory '/./bin'` hatası `build-phase5-chroot.sh`'de `/bin`, `/sbin`, `/lib` çıktılarını `/usr` altına birleştirerek giderildi; yerel kökte doğrulandı. `build_stage` artık hiç dosya kurmayan aşamayı hata sayıyor.
  * [ ] Temiz kökten yeniden çalıştırma (F5-30).
* [x] **H-04 Testler yalnızca Linux'ta geçiyordu.** `test_install_configs.py` içindeki POSIX simge bağı testleri Windows'ta `skipIf` ile atlanır.
* [x] **H-05 Faz 5 kapsamı planla uyuşmuyordu.** Kapsam derlendi ve VM testinde doğrulandı (bkz. Faz 5). Kalan kapsam F5-15, F5-17, F5-22, F5-26, F5-27 maddelerinde.
* [ ] **H-06 Windows'ta iki test kodlama yüzünden düşüyor.** `test_caelestia_env.py` ve `test_live_launcher.py` Windows konsolunda Türkçe karakter karşılaştırmasında başarısız; WSL/CI'da 28 test geçer. Kabul: `PYTHONUTF8=1` ya da test içinde kodlama sabitlenir.
* [ ] **H-07 Disk hijyeni.** VM testi 5-12 GB'lık geçici kök kopyası bırakıyor; WSL sanal diski büyüyüp Windows `C:` dolunca G/Ç hataları oluştu (6 Aralık). `iso/test-phase5-services.sh` ya da çağıran betik testten sonra `live-rootfs` kopyasını silmeli. Not: `wsl --manage --set-sparse true` `diskpart compact vdisk`'i engeller.

### Öneriler

* [ ] **T-01 BLFS derleme grafiği.** Her paket için manifest girdisi, SHA-256, bağımlılık ve test kaydı.
  * [x] Faz 5 grafiği (71 aşama) ve Faz 6 (DNF5 zinciri, Flatpak grubu, LLVM/Rust/Go, konteyner katmanı); manifestte 191 paket.
  * [ ] Faz 7 grafik yığını (Mesa, Qt6, Hyprland, Quickshell, Caelestia, SDDM, Plasma) → Calamares.
* [ ] **T-02 Ara kökleri saklama.** `build-system.yml` kökü 3 gün saklanan artifact olarak taşıyor; toolchain ve temel sistem kökleri release varlığı veya cache olarak tutulursa her düzeltmede 4 saatlik Faz 4 yeniden çalışmaz.
* [ ] **T-03 İşlemci taban politikası.**
  * [x] `scan-cpu-instructions.sh` ve `qemu64` VM testi var.
  * [ ] X86-64 taban seviyesinin (ör. x86-64-v2) kararı, bir yeni işlemcide ayrı boot testi, tarayıcının CI'a bağlanması.
* [ ] **T-04 CI'da KVM.** QEMU testleri varsayılan `accel=tcg`; runner'da `/dev/kvm` açılırsa `NOXOS_QEMU_ACCEL` ile hızlandırılabilir (TCG yedek).
* [ ] **T-05 Secure Boot anahtarları.** İmzalama anahtarları depoya girmez; CI'da GitHub secrets, OVMF testi test anahtarlarıyla ayrı kaydedilir. Anahtar değişimi O-05 ve F8 ile birlikte planlanır.
* [ ] **T-06 Helium paketleme kararı.** Manifestte `build: custom`; upstream ikilisini RPM olarak yeniden paketleme, lisans ve sandbox gereksinimleri değerlendirilmeli (upstream çıktı biçimi **doğrulanmadı**).
* [ ] **T-07 Yayın kapısı.** Release etiketi Faz 9 matrisinin geçmesine ve H-01..H-07'nin kapanmasına bağlanmalı; workflow başarısızlıkta ISO yayınlamıyor (yalnızca artifact).
* [x] **T-08 Rust araç zinciri ve `rpm-sequoia`.** Rust 1.100.1 derlendi, `rpm` 4.20.1 + `rpm-sequoia` 1.10.3'e geçildi (F6-01). Rust ayrıca Faz 7'de Matugen, Quickshell yardımcıları ve `zram-generator` için kullanılacak. Not: Rust ilk derlemede `stage0` derleyicisini ağdan indirir; chroot'a host DNS ayarı kopyalanır (`04-enter-chroot.sh`).
* [ ] **T-09 İmza doğrulaması.** Özetleri yalnızca ilk indirmeden sabitlenmiş paketler için resmi `sha256sum`/GPG imzasıyla doğrulama (F0-02).
* [x] **T-10 `sdbus-c++`.** `sdbus-c++` 2.4.0 kuruldu; `dnf5` `automatic` (otomatik güncelleme) ve `needs_restarting` eklentileriyle derlendi. `dnf5` D-Bus arka plan hizmeti PackageKit/Discover ile birlikte Faz 7'de.

## 7. Eski kimlik eşlemesi

| Eski | Yeni konum | Eski | Yeni konum |
|---|---|---|---|
| P0-01 host kontrolü | Faz 1 (`[x]`) | P1-06 Welcome | Faz 8 |
| P0-02 CI paket testi | Faz 8 CI (`[x]` testler, H-02 açık) | P1-07 firmware, 32-bit | F5-24, F6-08, Faz 9 |
| P0-03 paket mimarisi | F6-10 | P1-08 işlem bütünlüğü | F6-05 |
| P0-04 kurucu taslağı | Faz 8 kurucu, K-01 | P1-09 Faz 3-4 grafiği | F4-02 (`[x]`) |
| P0-05 ISO zinciri | Faz 8 (`[x]`) | P1-10 Flathub | F6-08 (`[x]`) |
| P0-06 live mount devri | Faz 8 | P1-11 NVIDIA | F5-26 |
| P0-07 `nox` yetkisi | F6-04 | P2-01 Plymouth | F5-29 |
| P0-08 paket güven sınırı | F6-03 | P2-02 terminal/font | Faz 7 |
| P1-01 manifest | F0-02 | P2-03 test/yayın kapıları | Faz 8 CI, T-07 |
| P1-02 yapılandırma katmanı | `08-install-configs.sh` (Faz 5/8) | P2-04 dokümanlar | Faz 9 durum doğruluğu (`[x]`) |
| P1-03 masaüstü bağımlılıkları | Faz 7 | P2-05 güncelleme/yayın bakımı | Faz 9, K-15 |
| P1-04 kısayollar, P1-05 tema | Faz 7 | H-xx, T-xx | 6. bölüm |

## 8. Çalışma günlüğü

- **29 Kasım 2026.** Ubuntu Base 24.04.5 arşivi Canonical SHA-256 listesiyle doğrulandı ve `NoxOS-LFS` adlı ayrı WSL2 örneğine alındı. Sıkı host kontrolü GCC 13.3 ve Binutils 2.42 ile geçti. `/mnt/noxos` derleme kökü `noxos` kullanıcısıyla çalışıyor. Çapraz derlemenin sekiz girdisi kurulumdan önce yeniden SHA-256 ile doğrulandı. Plan varsayımı olarak `.nox` geliştirme prototipi ile RPM dağıtım hattı ayrıldı.
- **29 Kasım 2026.** Binutils Pass 1 tamamlandı. Hedef bağlayıcı ve `readelf` sürüm çıktıları `/mnt/noxos/sources/.toolchain/binutils-pass1.log` içinde. Ardından GCC Pass 1 başlatıldı.
- **29 Kasım 2026.** LFS tabanının 90 kaynak ve yaması ayrı WSL2 derleme köküne kopyalandı. `verify-sources.py --verify-dir /mnt/noxos/sources` tüm dosyaları doğruladı. İlk çapraz derleme girdileri SHA-256, kalan girdiler upstream MD5 kayıtlarıyla denetlendi. BLFS, yayın paketleri ve imza doğrulaması açık.
- **29 Kasım 2026.** Kurucu taslağı salt okunur plan önizlemesine çevrildi. İzole disk verisiyle geçerli hedefin onayı, yanlış disk yolunda iptal ve takılı canlı medya reddi doğrulandı. Kurulum motoru ve gerçek disk kabulü açık.
- **29 Kasım 2026.** Flathub betiğinin gerçek `remote-add` çıkış kodu düzeltildi. Ayrı sistem ve kullanıcı depolarında ilk çalıştırma, tekrar, çevrimdışı hata ve bozuk depo koşulları doğrulandı. Kurucu altyapısı için Calamares seçildi. Paket ve sürüm uyarlaması açık.
- **29 Kasım 2026.** GCC Pass 1 ve Linux 6.16.1 API başlıkları derlendi. C ve C++ nesneleri ELF64 x86-64 olarak doğrulandı. Glibc derlemesi başladı. Bölüm 6 süreci, tam çapraz araç doğrulaması tamamlandığında başlamak üzere derleme kilidinde bekliyor.
- **29 Kasım 2026.** Geçici Glibc 2.42 kuruldu ve hedef yükleyiciyle C programı çalıştı. Bölüm 8'in 79 paketlik sırası doğrulanmış kaynak arşivleriyle kaydedildi. Libstdc++ Pass 1 derlemesi başladı.
- **29 Kasım 2026.** Faz 2 tamamlandı. `02-build-toolchain.sh --verify` hedef C ve C++ programlarını çalıştırdı ve dinamik bağımlılıkların hedef kökten çözüldüğünü doğruladı. Faz 3 başladı. İlk geçici araç olan M4 derlendi ve hedef yükleyiciyle sürüm testi geçti.
- **29 Kasım 2026.** Bölüm 6'nın 17 çapraz aracı GCC Pass 2 dahil tamamlandı. Bölüm 7 için yalıtılmış chroot çalıştırıldı ve Gettext derlemesi başladı. Chroot bağları dış mount namespace'te görünmüyor. Bölüm 8 sırasının 79 konumu LFS 12.4-systemd kitap diziniyle aynı çıktı.
- **29 Kasım 2026.** Bölüm 7'nin altı yerel aracı tamamlandı. Chroot içinde yerel C programı çalıştı ve PTY açıldı. Faz 4 için 79 tarif üretildi ve SHA-256 bundle doğrulaması geçti. Chroot'ta nihai bölüm `man-pages` ile başladı. Linux 6.16.1 canlı kernel ayarları Kconfig tarafından kabul edildi ve `bzImage` derlemesi başladı.
- **29 Kasım 2026.** Canlı kök hazırlama betiği izole dosya düzeninde derleme kaynaklarını, geçici hesabı, günlükleri ve örnek makine/SSH kimliklerini dışarıda bıraktı. Initramfs paketleyici gerçek hedef araçları ve kitaplıklarından CPIO arşivi üretti. Arşiv açıldığında altı komut sürüm çıktısı verdi. Systemd açılış testi nihai sistem ve kernel çıktılarını bekliyor.
- **29 Kasım 2026.** Linux `6.16.1-noxos` kernel'i (`vmlinuz-6.16.1-noxos`, SHA-256 doğrulamalı) ve hedef araçlı initramfs ile üretilen ISO QEMU SeaBIOS ve OVMF altında canlı köke ulaşıp kapandı (`NOXOS_OWN_KERNEL_OK`). `configs/hyprland/hyprland.conf` içindeki `Super+Shift+S` çakışması giderilip XWayland ölçekleme kuralı eklendi, `starship.toml` için `noxos` paleti (`surface`) ve `fastfetch/noxos.ascii` tanımlandı, `noxos-welcome.py` hata/offline/profil korumalarıyla güçlendirildi ve `08-install-configs.sh` yapılandırma kurulum katmanı eklendi. Bölüm 8 chroot derlemesi arka planda sürüyor.
- **29 Kasım 2026.** `caelestia-env.sh` için `swww` hazır bekleme, `current-wallpaper` kalıcılığı ve eksik araç koruması eklendi. Plymouth (`noxos` script teması + `logo.png`), `%wheel` `sudoers.d/10-wheel` (`0440`) ve ZRAM/inotify `sysctl.d/99-noxos.conf` dosyaları `08-install-configs.sh` katmanına bağlandı. `noxos-installer.py` önizlemesine donanım kimliği (`serial`/`model`/`size`) yeniden doğrulaması, POSIX kullanıcı adı denetimi ve `--json-plan` eklendi.
- **29 Kasım 2026.** `locale.conf` (`tr_TR.UTF-8`), `vconsole.conf` (`KEYMAP=trq`) ve LFS `/usr/lib` düzenine uyumlu `rpm/macros.noxos` eklendi; `test_stage_live_rootfs.py` ile `07-stage-live-rootfs.sh` + `08-install-configs.sh` uçtan uca temizlik/kimlik testi (`root` altında) geçti. Faz 6 için `packaging/rpm/generate_base_specs.py` eklendi ve Bölüm 8'in tamamlanan 26 aşamasından 9550 tekil dosyalı RPM spec manifesti üretti. Toplam 61 yerel test geçti; chroot `gcc` test paketi arka planda sürüyor.
- **29 Kasım 2026.** Canlı oturum kurucu başlatıcısı (`configs/live/noxos-launch-installer.sh`, `.desktop` girişleri) ve Calamares temel yapılandırması (`installer/calamares/`) yalnızca `--live` kapsamına bağlandı (`test_live_launcher.py` ve `test_install_configs.py` doğruladı); `README.md` dizin ağacı güncellendi ve 63 yerel testin tamamı geçti.
- **29 Kasım 2026.** `configs/matugen/` şablonları, `configs/kitty/` terminal ayarları, Hyprland varsayılan `colors.conf` ve `NetworkManager/conf.d/wifi-backend.conf` (`iwd`) `08-install-configs.sh` katmanına eklendi. `iso/live-init.sh` hata yolu seri konsola da raporlayacak biçimde güncellendi; `iso/test-live-init-errors.sh` ile `vmlinuz-6.16.1-noxos` üzerinde eksik `filesystem.squashfs` kurtarma kabuğu QEMU BIOS'ta doğrulandı.
- **29 Kasım 2026.** SDDM Wayland (`10-noxos-wayland.conf`), yalnızca `--live` kapsamlı `20-live-autologin.conf`, XDG masaüstü portalları (`hyprland-portals.conf`, `kde-portals.conf`), PipeWire RT limitleri, `resolved`/`80-noxos.preset`/`85-noxos-nvidia.preset`, kurulu sistem Welcome autostart girişi, Calamares modül ayarları (`installer/calamares/modules/*.conf`) ve `sources/noxos-desktop-manifest.json` tamamlanarak `08-install-configs.sh` ve CI doğrulamasına bağlandı; `SpaceGrotesk.ttf` `assets/fonts/` altına taşındı.
- **30 Kasım 2026.** Kullanıcı talebi üzerine 16 Zapret2 DPI aşım profili (`configs/etc/zapret2/presets.json`), hedef kökte preset ve servis etkinleştirme aracı (`apply-preset.py`), `zapret2.service` / `noxos-zapret2-run.sh`, `noxos-desktop-manifest.json` (`zapret2`, `nftables`, `luajit`, `libnetfilter_queue`), `08-install-configs.sh --zapret2-preset` ile `noxos-installer.py` / `noxos-welcome.py` preset seçimi eklendi. `05-prepare-final-system.sh` içine isteğe bağlı `--testsuite 0|1` parametresi eklenerek Bölüm 8 derlemesi `gcc` adımından hızlandırılmış tarifle yeniden başlatıldı.
- **30 Kasım 2026.** `noxpkg/` prototipi depodan kaldırıldı; yerine DNF5 ve Zapret2 komutlarını (`nox install`, `nox remove`, `nox update`, `nox search`, `nox info`, `nox list`, `nox zapret2`) sarmalayan `packaging/nox/nox.py` (`/usr/bin/nox`) ve `packaging/nox/test_nox.py` eklendi.
- **30 Kasım 2026.** Bölüm 8'in tamamı (`79/79` paket, `systemd 257.8` dahil) chroot içinde kuruldu (`verified`). `09-verify-phase4-iso.sh` ile canlı kök, `08-install-configs.sh` çıktıları ve `79` RPM spec (`50.441` tekil dosya) üretildi; `noxos-systemd-test.iso` (`1.5 GB`, `6.16.1-noxos` çekirdeği) QEMU SeaBIOS ve OVMF'de `systemd`'ye geçerek ayrık makine kimlikleriyle doğrulandı. Birim testleri (`42/42`) ve manifest kontrolleri geçti.
- **30 Kasım 2026.** GitHub Actions ilk CI koşusu (`46457307218`) `success` tamamlandı; ardından plan denetimindeki 1-2-3-4 teknik ve kapsam boşlukları (`Secure Boot` açık, `O-01..O-04` dahil, kernel ZRAM/DM_CRYPT/NFQUEUE/SIMPLEDRM ayarları ve `--install-modules`, BLFS Faz 5-8 bağımlılık manifesti, Caelestia varsayılan arka planı `default.png`, `shellprocess-zapret2.conf` ve LUKS2 kurucu yapılandırması, mikrocode/Plymouth/kurtarma/safe-graphics/SHA-256 medya doğrulamalı initramfs ve ISO akışı, `packaging/rpm/repo_manager.py` yerel repo/GPG yöneticisi) uygulanarak doğrulandı.
- **30 Kasım 2026.** Evrensel paket desteği (Tam Çözüm) eklendi: `packaging/nox/universal.py` ve güncellenen `packaging/nox/nox.py` ile DNF5/RPM'in yanında `.deb` -> `.rpm` dönüştürücü (`nox install ./paket.deb` / `nox deb2rpm`), izole Debian Distrobox (`--sandbox`), Arch Distrobox AUR köprüsü (`aur:<paket>` / `--aur`), Flatpak (`flatpak:<id>`) ve AppImage yönetimi eklendi; `fuse3`, `crun`, `conmon`, `slirp4netns`, `fuse-overlayfs`, `podman`, `distrobox` paketleri manifestlere, `/etc/containers/{registries.conf,policy.json}` `08-install-configs.sh` katmanına ve `CONFIG_FUSE_FS` / `CONFIG_USER_NS` / `CONFIG_VETH` / `CONFIG_BRIDGE` / `CONFIG_NF_NAT` çekirdek yapılandırmasına bağlandı.
- **30 Kasım 2026.** Faz 5 başlangıcı (Antigravity oturumu `d36c5ecf`, sonradan `master`'a alındı): hostname, hosts, nsswitch, `systemd-networkd` (`20-wired.network`), `resolved`/`timesyncd` etkinleştirmesi ve ZRAM servisi (`noxos-zram.service`) eklendi. `10-build-phase5.sh` ve `build-phase5-chroot.sh` ile 12 paketin kaynakları SHA-256 ile sabitlendi (`libnfnetlink` ve `jansson` yeni bağımlılık). 16 zapret2 presetinin tamamı `nfqws2` ile doğrulandı. Firefox yerine Helium seçildi. Phase 5 VM servis testi başarısız: `nft` `libgmp` içinde SIGILL veriyor, neden açık.
- **3 Aralık 2026.** Antigravity çalışması `master`'a alındı (PR #1). Ağır derlemeleri GitHub'a taşımak için `.github/workflows/build-system.yml` eklendi. İlk koşu `useradd: UID 1001 is not unique` ile düştü; build kullanıcısı UID 2001 yapıldı (PR #2) ve koşu yeniden başlatıldı. Sonuç bu kayıt yazılırken bilinmiyor. ROADMAP durumu gerçek duruma göre güncellendi.
- **3 Aralık 2026.** Kurucu kapsamına O-05 (Windows yanına kurulum) eklendi. Tarama bulguları "Hatalar ve Öneriler" bölümünde H-01..H-05 ve T-01..T-07 olarak kaydedildi.
- **4 Aralık 2026.** GMP jenerik derlendi (`--host=none-linux-gnu`) ve Faz 5 VM servis testi yerelde BIOS ve UEFI'de geçti (H-01 kapandı). GitHub koşusu toolchain aşamasında kaynak indirme ağ zaman aşımıyla düştü; yerel WSL derlemesine devam ediliyor.
- **4 Aralık 2026.** CI kaynak indirmesi sağlamlaştırıldı (`fetch-sources.sh`), H-04 kapatıldı, H-03 mevcut kökte doğrulandı (temiz kök CI'da açık).
- **4 Aralık 2026.** D-Bus'un LFS Bölüm 8'de zaten kurulu olduğu doğrulandı; Faz 5 VM testine D-Bus kontrolü eklendi ve BIOS/UEFI'de geçti. Sıradaki: polkit zinciri (`pcre2`, `glib`, `duktape`, `linux-pam`).
- **4 Aralık 2026.** `pcre2` 10.45 ve `glib` 2.84.4 yerel kökte derlendi (glib SHA-256 resmi `sha256sum` ile eşleşti; pcre2 özeti resmi liste olmadığı için ilk indirmeden sabitlendi, imza ayrıca doğrulanmadı). VM testine `gio`, `pcre2grep` ve `gdbus` kontrolleri eklendi; BIOS ve UEFI'de geçti. Faz 5 NetworkManager, PipeWire, udisks2 ve UPower için `glib` hazır.
- **4 Aralık 2026.** `ell` 0.83 ve `iwd` 3.12 derlendi (SHA-256 değerleri kernel.org'un imzalı `sha256sums.asc` dosyalarıyla eşleşti). Çekirdek ayarına kablosuz yığın, `iwd` gereksinimleri ve Wi-Fi sürücü modülleri eklendi, çekirdek yeniden derlendi. VM testi `mac80211_hwsim` ile sanal `wlan` aygıtını `iwctl` üzerinden görüp BIOS ve UEFI'de geçti. Test betiği ve workflow `modules.dep` üretimini (`depmod`) ekledi.
- **4 Aralık 2026.** `libndp` 1.9, `curl` 8.23.0, `libxml2` 2.15.4, `libxslt` 1.1.45 ve `NetworkManager` 1.50.0 (`crypto=null`, `polkit=false`, iwd arka ucu) derlendi; libxml2, libxslt ve NetworkManager özetleri resmi dosyalarla eşleşti, libndp ve curl ilk indirmeden sabitlendi (imzalar doğrulanmadı). VM testinde NetworkManager `libffi` içinde SIGILL verdi: LFS'in `--with-gcc-arch=native` bayrağı AVX üretiyordu. `libffi` jenerik (`x86-64`) yeniden derlendi, tarif düzeltildi; VM testi BIOS ve UEFI'de geçti.
- **4 Aralık 2026.** Ses grubu derlendi: `alsa-lib` 1.2.14, `libsndfile` 1.2.2 (GCC 15 C23 varsayılanı nedeniyle `-std=gnu17`), `lua` 5.4.8 (statik, `-fPIC`), `pipewire` 1.4.9 (BlueZ, kamera, JACK, PulseAudio köprüsü, X11 kapalı) ve `wireplumber` 0.5.12 (`system-lua`). VM testi BIOS ve UEFI'de geçti; PipeWire çekirdeği ve WirePlumber durumu doğrulandı. `iso/test-phase5-services.sh` artık ilk hatada durmuyor, tüm başarısız kontrolleri toplayıp raporluyor. Yeni `scripts/scan-cpu-instructions.sh` derleme kökünde taban işlemcide çalışmayan AVX/BMI2/ADX komutlarını tarıyor (`libgmp` ve `libffi` temiz). `alsa-lib`, `pipewire` ve `wireplumber` arşiv özetleri ilk indirmeden sabitlendi (imza doğrulanmadı); `libsndfile` ve `lua` resmi özetlerle eşleşti. `udisks2` ve `UPower` `polkit` gerektirdiğinden PAM/polkit grubuna bırakıldı. WSL sanal diski dolunca G/Ç hatası verdi: test kopyaları artık otomatik silinmeli.

- **6 Aralık 2026.** Faz 5'in kalan paketleri toplu derlendi ve tek VM testinde doğrulandı (13 kontrol, BIOS ve UEFI). Yolda çıkan sorunlar: `json-c` CMake 4 için `-DCMAKE_POLICY_VERSION_MINIMUM=3.5`, `plymouth` `freetype`/`libevdev`/`libxkbcommon` ister, `efivar` `mandoc` olmadan yalnızca `src` derlenir, `duktape` ve `keyutils` `DESTDIR`'i yok sayıyordu (aşama artık hiç dosya kurmazsa hata verir), `polkit` 126 `js_engine` seçeneğini kaldırmış, `udisks2` yedi `libblockdev` eklentisi ve `libbytesize`/`keyutils`/`libnvme` ister, `power-profiles-daemon` testleri kapatılmalı, `firewalld` etiket arşivinde `configure` yok (sürüm tarball'ı kullanıldı), `linux-firmware` artık `regulatory.db` içermiyor (`wireless-regdb`) ve `iwlwifi` `intel/` altında. `shadow` kendi örnek `/etc/pam.d` dosyalarıyla PAM yapılandırmasını eziyordu (aşamadan kaldırıldı). Test hatası: `plymouth`, `wpctl`, `firewalld` ve `firewall-cmd` için `--version` seçeneği yok; PPD biriminin `After=multi-user.target` sırası doğrulama hizmetiyle kilitleniyordu (`--job-mode=ignore-dependencies`). Seri konsol çıktısı kaybolduğu için doğrulama sonuçları `ttyS1`'e taşındı. Çekirdeğe `firewalld` için nftables seçenekleri eklendi ve yeniden derlendi. Arşiv özetleri ilk indirmeden sabitlendi (imzalar doğrulanmadı); `freetype` ve `lua` resmi özetle eşleşti.

- **6 Aralık 2026.** Faz 6 DNF5 zinciri derlendi: `libarchive` 3.8.1, `sqlite` 3.50.4, GnuPG zinciri (`libgpg-error` 1.55, `libassuan` 3.0.2, `npth` 1.8, `libgcrypt` 1.11.1, `libksba` 1.6.7, `gnupg` 2.4.8 `dirmngr`/`gpgsm`/`scdaemon` kapalı, `gpgme` 1.24.3), `rpm`, `libsolv` 0.7.41, `librepo` 1.22.1, `fmt` 12.2.1, `toml11` 4.4.0, `createrepo_c` 1.2.6, `dnf5` 5.4.9.0. Sorunlar: `rpm` kaynak ağacında `build/` dizini var (`nox-build` kullanıldı), `createrepo_c` koşulsuz Doxygen ister (`doc` alt dizini çıkarıldı), `dnf5` eklentilerinin birkaçı `sdbus-c++` ister (çıkarıldı). `rpm` 4.20.1 OpenPGP için yalnızca Sequoia'yı (Rust) ya da imzaları reddeden bir taslağı destekliyor: `rpmsign` "Unsupported OpenPGP signature" verdi; OpenSSL/libgcrypt arka uçları ve anahtar türü değiştirmek fark etmedi. `rpm` 4.19.1.1'e (`WITH_INTERNAL_OPENPGP`) geçildi; üst üste kurulan iki sürümün dosyaları karıştığı için ("Duplicate Os entries") eski dosyalar silinip temiz yeniden derleme yapıldı, `rpmsign` ardından başarılı. VM testine `dnf` kontrolü eklendi ve BIOS+UEFI'de geçti: imzalı paket kurulur, imzasız paket ve bozuk `repomd.xml` reddedilir. CPU taraması temiz.
- **6 Aralık 2026.** ROADMAP v5.0: yapı baştan kuruldu. Tamam/açık işaretleri ve kısmi işler için biten/kalan alt maddeleri, faz tablosu, kayıtlı kararlar, tek kimlikli maddeler ve eski kimlik eşlemesi eklendi; P0/P1/P2, K/O ve H/T listelerindeki tekrarlar fazlara bağlandı, bayat durum cümleleri kaldırıldı.
- **7 Aralık 2026.** Paket deposu adresi `depo.velnoxy.lol` olarak belirlendi (Cloudflare R2; `velnoxy.lol` DNS'i Cloudflare'de, `depo` alt alan adı boştaydı). `noxos.repo` var olmayan `repo.noxos.org` yerine yeni adresi gösteriyor ve her depoda `repo_gpgcheck=1` açıldı; `repo_manager.py` anahtar kimliği güncellendi. R2 kurulumu, imzalama anahtarı ve CI yükleme adımı açık (F6-03). `os-release` ve Calamares markalamasındaki `noxos.org` web sitesi adresi değişmedi.
- **7 Aralık 2026.** NoxOS paket imzalama anahtarı kullanıcı tarafından Ubuntu WSL'de üretildi (ed25519 birincil yalnızca onaylama, ed25519 imzalama alt anahtarı). Genel anahtar depoya eklendi ve `08-install-configs.sh` ile kuruluyor (`.gitattributes` satır sonunu LF'de tutuyor). NoxOS `rpm` 4.19 anahtarı içe aktardı ve alt anahtarla imzalanan test paketini doğruladı. CI secret'ları (`NOXOS_SIGNING_KEY`, `NOXOS_SIGNING_PASSPHRASE`) eklendi, yedekler USB'de.
- **7 Aralık 2026.** NoxOS paket deposu canlıya alındı: `https://depo.velnoxy.lol/rolling/x86_64/{core,desktop,apps}/`. İlk paket `noxos-repos` (depo tanımları + genel anahtar). `publish-repo.yml` paketi gerçek alt anahtarla imzaladı, üç depoyu indeksleyip `repomd.xml` dosyalarını imzaladı ve R2 alanı `depo`'ya yükledi; temiz Fedora kabında `dnf5` paketi depodan imza doğrulamasıyla kurdu. Yerelden yapılan bağımsız kontrolde `repomd.xml` imzası yayınlanan genel anahtarla `Good signature` verdi.
- **7 Aralık 2026.** Faz 6'nın Go/Rust gerektirmeyen kalanı tamamlandı. Flatpak grubu derlendi (`shared-mime-info`, `gdk-pixbuf`, `appstream` için `itstool`/Docbook'suz NoxOS yaması `packaging/patches/`, `pyparsing`); `sdbus-c++` ile `dnf5` eklentileri açıldı; `scripts/12-rpm-bootstrap.sh` temel sistemi 176 paket olarak RPM veritabanına kaydetti (sürüm ayrıştırıcısı `dnf5-5.4.9.0` gibi rakamlı adları ve git özetli sürümleri doğru ayırır; `rpm` 4.19 tırnak içinde glob karakterlerini harf olarak alır). VM testine `flatpak`, `rpmdb`, `dnftx` ve `nox` kontrolleri eklendi; 18 kontrol BIOS ve UEFI'de geçti. Flathub ağ testi VM'de HTTPS bağlantısı kurulamadığı için atlandı.
- **8 Aralık 2026.** Faz 6'nın Go/Rust gerektiren kısmı tamamlandı. LLVM/Clang 23.1.7, Rust 1.100.1 ve Go 1.27.4 derlendi; `rpm` 4.20.1 + `rpm-sequoia` 1.10.3'e geçildi (T-08). Konteyner katmanı derlendi: `crun`, `conmon`, `fuse-overlayfs`, `passt`, `netavark`, `podman` 6.2.1, `distrobox`. Sorunlar ve çözümler:
  * LLVM bellek yetersizliğinden öldürüldü: iş sayısı bellekten hesaplanıyor (iş başına ~1,5 GB), WSL belleği 12 GB yapıldı.
  * `rpm-sequoia` `libclang` istedi: Clang aşaması eklendi.
  * Eski `rpm` dosyalarını silen geniş desen `librpm_sequoia`'yı da siliyordu: dört kütüphane adıyla silinir.
  * `netavark`'ın `build.rs` dosyası `proto` dizinini yanlış yerde arıyordu: `sed` ile düzeltilip `grep` ile doğrulanır.
  * `crun` "bpf create: Function not implemented" verdi: çekirdeğe `BPF_SYSCALL` ve `CGROUP_BPF` eklendi.
  * Rust `stage0` indirmesi chroot'ta DNS çözemedi: `04-enter-chroot.sh` host `resolv.conf`'unu kopyalar.

  Başarısız derlemelerin `/tmp` artıkları her çalıştırmada temizlenir. `dnftx` kontrolü eşzamanlı ve `SIGKILL` ile kesilen işlemleri kapsıyor (F6-05); `toolchain` ve `podman` kontrolleri eklendi. Sonuç: RPMDB 188 paket, **20 kontrol BIOS ve UEFI'de geçti**, CPU taraması temiz (Rust/Go/LLVM çalışma zamanı seçimi yapan dosyalar izin listesinde). Flathub VM'de yine atlandı; `zapret2` durdurulunca da ağ yoktu, neden QEMU kullanıcı ağı.
- **9 Aralık 2026.** Faz 7 grup 1 (Wayland, X, Mesa, Xwayland, fontlar) derlendi ve VM testinde 21 kontrol BIOS ve UEFI'de geçti; RPM veritabanında 254 paket. Sorunlar ve çözümler:
  * `fontconfig` 2.18 `meson` ≥ 1.11 istedi: `meson` 1.12.1'e güncellendi (eski kayıt dizini silinir).
  * `libxkbfile` 1.2 yalnızca `meson` ile derleniyor (`configure` betiği yok).
  * `spirv-llvm-translator` 23.1.4 kendi `spirv-headers-tag.conf` dosyasındaki SPIRV-Headers sürümünü ister: o sürüm yalnızca bu aşamada kullanılır, sistem başlıkları değişmez.
  * `libclc` LLVM 23'te tek hedefli yeni düzene geçti ve Mesa 26.3 onu yalnızca rusticl veya Microsoft CLC açıksa ister: aşama çıkarıldı.
  * Mesa 26.3 `libdrm` ≥ 2.4.133 istedi: `libdrm-update` aşaması (RPM kaydında `libdrm`).
  * RPM bootstrap: `python-markupsafe` aşaması LFS `markupsafe` paketine yeniden adlandırıldı; rpm `unshare` eklentisi chroot'ta (`/` bağlama noktası değil) `%sysusers` betiğinde başarısız olduğu için `rpm -U --justdb` çağrısına `--noplugins` eklendi.
  * CPU taraması: Mesa'nın BLAKE3 ve AMD addrlib AVX2 kodu ile `bindgen`/`cbindgen`'in `memchr`/`aho_corasick` kodu çalışma zamanında işlemci denetimi yapar; izin listesine eklendi.
  * Kullanıcı kararı: KDE Plasma ilk sürümden ertelendi, ilk hedef açılan live ISO (Bölüm 3).
- **9 Aralık 2026.** Faz 7 grup 2 ve 3 derlendi: Qt 6.12.1 ve masaüstü yığını (Hyprland 0.57.2, Quickshell, Caelestia 2.5.0, `caelestia-cli`, kitty 0.48.2, `libqalculate`, `aubio`, `libcava`, fontlar). RPM veritabanında 314 paket; VM'de 23 kontrol BIOS ve UEFI'de geçti (`qt`, `desktop` yeni). Sorunlar ve çözümler:
  * `qtbase` derlemesi bitti, son doğrulama kütüphane yolunu bulamadı: bir saatlik derleme atılmadan aşama elle tamamlandı; doğrulama `LD_LIBRARY_PATH` ile düzeltildi.
  * Pango 1.90 Pango 2.0 geliştirme serisidir (`pango2.pc`): kararlı 1.56.4 (glib 2.84 uyumlu) kullanıldı; `fcfreetype.h` zorunlu eklendi.
  * `librsvg` 2.63 `cargo-c` ister: Rust aşaması eklendi. `giflib` belgeleri için ImageMagick gerekir: yalnızca kütüphane kuruldu.
  * Hyprland 0.57 `hyprwire` ister; GCC 15.2 libstdc++ `std::ranges::starts_with` ve `std::string::subview` sunmaz: iki satır yamalandı (tüm projedeki hatalar `ninja -k 0` ile önceden toplandı).
  * Quickshell'in sabitlenen commit'i Qt 6.12 `moc` denetiminde derlenmedi: ana dal kullanıldı. Caelestia derlemesi git deposu bekler: sürüm ve revizyon açıkça verildi. `m3shapes` ve Caelestia eklentileri `$ORIGIN` RPATH ister (kütüphaneler aynı modül dizininde).
  * kitty 0.49+ gölgelendiriciler için Slang derleyicisi ister: son Slang'sız sürüm 0.48.2 kullanıldı; `simde`, `xxhash`, Symbols Nerd Font eklendi.
  * `aubio` kaynağındaki eski `waflib` Python 3.12+'da çalışmaz: silinip güncel waf kullanıldı.
  * CPU taraması: Qt (`qsimd`), libjpeg-turbo (`jsimd`), xxHash, Rust crate'leri (zune-jpeg, simdutf8, memchr), kitty ve `kitten` (Go) çalışma zamanında işlemci denetimi yapar; izin listesine eklendi.
- **9 Aralık 2026.** İlk açılan canlı masaüstü ISO'su: `iso/build-live-desktop-iso.sh` (rootfs hazırlığı, `08-install-configs.sh --profile caelestia --live`, `14-stage-live-desktop.sh`, modüller, initramfs, SquashFS) ve `iso/boot-live-desktop.sh` (QEMU/KVM, QMP ekran görüntüsü, tuş ve metin gönderme). BIOS ve UEFI'de ~6 sn'de açılır; tty1'de `noxos` otomatik giriş yapar, `start-hyprland` Hyprland'ı ve `caelestia shell -d` Caelestia kabuğunu başlatır. Bulunan ve giderilen sorunlar:
  * Kökte `/etc/profile` yoktu: oturum açma kabukları `/etc/profile.d` betiklerini hiç çalıştırmıyordu. Standart `/etc/profile` eklendi.
  * Hyprland 0.57 yalnızca Lua okuyor: eski `hyprland.conf` kaldırıldı, `hyprland.lua` yazıldı (Caelestia küresel kısayolları, Türkçe Q klavye).
  * Simge teması yoktu (başlatıcıda damalı kareler): Papirus eklendi, Quickshell `QS_ICON_THEME` ile kullanır.
  * Windows çıkışında 72 metin dosyası CRLF'liydi (`os-release`, `sudoers`, `nox` dahil; `nox` `env: python3
` ile çalışmıyordu): `.gitattributes` artık her yerde LF zorlar.
  * Paket yönetimi canlı ISO'da doğrulandı (Y): ağ DHCP ile gelir, `dnf5 repo list` üç NoxOS deposunu gösterir, depo meta verisi `depo.velnoxy.lol`'dan indirilir ve imza anahtarı (`74FE0D64…6E07540A`) içe aktarılır, `nox list` kurulu 300+ paketi listeler.
  * `NOXOS_LIVE_DEBUG=1` ikinci seri porta süreç ve Hyprland günlüğü yazar. Açık: `noxos-logo` simgesi, SDDM yerine getty otomatik girişi geçici, portal'lar, swww/matugen/cliphist, uygulamalar, F7-UPD.
  * Açık (Ventoy): ISO Ventoy ile açılmıyor; `live-init.sh` medyayı `findfs LABEL=NOXOS_LIVE` ile arar, Ventoy ISO'yu dosya olarak sunar. Yapılacak: `/dev/mapper/ventoy` ve bölümlerdeki `.iso` dosyası için yedek arama (exFAT, loop, dm çekirdek desteği kontrolü), medya bulunamazsa görünür hata ve kabuk, varsayılan girişten `quiet` kaldırılması. Şimdilik ISO doğrudan USB'ye yazılır (hibrit GPT).
  * Açık (NVIDIA): Lenovo 82XV (RTX 4050, i5-12450H) üzerinde ISO EFI aşamasından sonra siyah ekranda kalır; `nomodeset` ile masaüstü açılır (yazılım render). Neden büyük olasılıkla `nouveau` + RTX 40 GSP firmware. Bekleyen değişiklik (`iso/build-iso.sh`, commit edilmedi): varsayılan girişe `nouveau.modeset=0`, Safe Graphics girişine `nomodeset`, GRUB bekleme 5 sn. Kalıcı çözüm: nouveau GSP firmware doğrulaması ya da NVIDIA sürücüsü.
  * Açık (NVIDIA, 9 Aralık 2026, Lenovo 82XV RTX 4050 AD107): `nouveau` sistemi kilitliyor (`nouveau.modeset=0` yetmiyor, GSP başlatması probe aşamasında takılıyor); `modprobe.blacklist=nouveau` ile Intel iGPU üzerinde masaüstü açılıyor. ISO varsayılan girişi bu yüzden `modprobe.blacklist=nouveau`, "All GPU Drivers" girişi deneysel. `ad107/gsp` firmware bağlantıları düzeltildi (copy-firmware.sh). Yapılacak: nouveau GSP takılmasının nedeni (dmesg, firmware/çekirdek uyuşması) ya da NVIDIA açık çekirdek modülü + kullanıcı alanı paketi; kurulu sistemde `/etc/modprobe.d` kara listesi (Calamares aşaması).
  * Gerçek donanım (Lenovo 82XV, 9 Aralık 2026): masaüstü (Hyprland + Caelestia) ve Helium sorunsuz çalışıyor (Intel iGPU, nouveau kapalı). NVIDIA ertelendi; kalan işler: Thunar/mpv/hyprland-guiutils, depoya gerçek RPM, Calamares + SDDM.
  * Paket deposu (10 Aralık 2026): `packaging/rpm/export_bootstrap_repo.py` bootstrap RPM adreslerinden (320 paket, 2,5 GB) imzasız `core` (183) ve `desktop` (137, Helium dahil) düzeni üretir. Açık: `createrepo_c` WSL ana makinesinde yok; imzalama ve R2 yüklemesi sende (CI yalnızca `noxos-repos` üretir, bootstrap RPM yerelden gelir).
  * Uygulamalar (10 Aralık 2026): Thunar (gtk3, libxfce4util, xfconf, libxfce4ui, exo), mpv (ffmpeg 9.0.3, libass, libplacebo 7.387.0) ve hyprland-guiutils (hyprtoolkit 0.8.0) derlendi; `chk_apps` VM testi BIOS ve UEFI geçti (mpv taban işlemcide oynattı). Açık: Yazi, Neovim, Grim/Slurp/Swappy, Hyprlock.
  * Kurulum öz-sınaması (10 Aralık 2026): `iso/test-install-boot.sh` (NOXOS_INSTALL_TEST=1 test ISO) sanal NVMe diske GPT/ext4 kurup dracut + GRUB (x86_64-efi) ile UEFI açılışta `noxos login:` istemine ulaştı. Bulunanlar: çekirdekte NVMe yoktu (eklendi), GRUB yalnızca i386-pc kuruluydu (grub-efi aşaması), dracut systemd modülleri `systemd-sysusers` yokluğundan bozuk (klasik init: `configs/etc/dracut.conf.d/10-noxos.conf`). Calamares 3.3.14 derlendi, `dracut` adımı akışta, branding/instances/LUKS2 düzeltildi; Calamares GUI uçtan uca denenmedi. Kurulum boyutu > 10 GB (welcome requiredStorage 12 -> artırılmalı). Açık: systemd-sysusers, btrfs/xfs çekirdekte yok, Secure Boot (shim) kurulum akışı, libpwquality, kurulu sistemde NVIDIA kara listesi.
