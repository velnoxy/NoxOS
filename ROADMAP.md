# NoxOS: Uygulama ve Doğrulama Yol Haritası (Revize v4.3)

Bu dosya hedef mimariyi ve kalan işleri tanımlar. Test ISO'sunun BIOS ve UEFI açılışı doğrulandı. NoxOS çekirdeğiyle açılan dağıtım kökü, kurulu masaüstü ve disk kurulumu aşağıdaki kabul aşamalarına bağlıdır.

**Proje Adı:** NoxOS  
**Mimari:** `x86_64` (LFS 12.4-systemd tabanı, BLFS ve DNF5/RPM hedefi)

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

## Durum ve Tamamlama Kuralları

- Bir dosyanın bulunması, o özelliğin hedef sisteme kurulup çalıştığı anlamına gelmez.
- `[x]` yalnızca uygulaması ve ilgili kabul testi tamamlanan işlerde kullanılmalı. Yapılandırma taslağı, sözdizimi kontrolü veya tarayıcı boot simülatörü tek başına yeterli değildir.
- Her işin çıktısı, bağımlılıkları ve doğrulama komutu/testi tanımlanmalı; başarısız işler sonraki fazı başlatmamalı. K-16 kapsamında tekrarlanan maddeler tek görev ve kanıt kaydına bağlanmalı.
- Bu tarama yerel kaynak koduna dayanır. Linux runtime, fiziksel donanım, uzak depo ve gerçek CI sonucu doğrulanmadı.
- Bölümleme, biçimlendirme, mount, kullanıcı/parola değişikliği, anahtar üretimi ve yayın işlemleri yalnızca belirlenmiş izole hedefte ve açık onayla yürütülmeli.

## Öncelikli Düzeltme Listesi

### P0: Derleme ve doğrulama engelleri

* [x] **P0-01 Host kontrolünü düzelt:** LFS 12.4-systemd doğrulaması WSL2 Ubuntu 26.04.1 üzerinde `sudo bash scripts/check-host-isolated.sh` ile geçti. Betik özel mount namespace içinde `/bin/sh` için Bash kullanır ve kontrolleri derleme kullanıcısı olarak çalıştırır. Çekirdek, PTY, awk/yacc ve C++ derleme/çalıştırma doğrulandı. `python3 -B -m unittest discover -s scripts -p 'test_*.py' -v` ile 16 test geçti. WSL'deki Binutils 2.46, LFS 12.4'ün test ettiği 2.45'i aşıyor. Bu ortamda toolchain derlemesi henüz doğrulanmadı.
* [x] **P0-02 CI paket testi sözleşmesini düzelt:** Workflow, `packaging/nox/test_nox.py` (`nox install`/`remove`/`update`/`search`/`info`/`list`/`zapret2` DNF5 sarmalayıcı testleri) ve `packaging/rpm/test_generate_base_specs.py` testlerini çalıştırır; eski `noxpkg/` prototipi kaldırıldı. GitHub Actions CI (`velnoxy/NoxOS`, koşu `46457307218`) `ubuntu-24.04` üzerinde `Validate Environment and Sources` ve `Build and Boot a Test ISO` işleriyle geçti.
* [x] **P0-03 Paket mimarisini tekleştir:** Kurulu NoxOS ve ilk yayın için paket sahipliği RPMDB'de, işlemler DNF5'tedir (`nox` komutu kullanıcı arayüzü olarak doğrudan `dnf5` çağırır). Eski `noxpkg/` ve `.nox` prototipi depodan kaldırıldı. RPM bootstrap ve kabul testleri Faz 6 kapsamındadır.
* [ ] **P0-04 Kurucu taslağını dürüst ve güvenli hale getir:** `installer/noxos-installer.py` salt okunur önizleme yapar, kullanımda ve salt okunur diskleri listeden çıkarır, onay öncesi donanım kimliği (`size`/`model`/`serial`) kararlılığını ve POSIX kullanıcı adı kurallarını doğrular (`--json-plan` destekli), parola toplamaz. Gerçek Calamares işlem motoru ve gizli/tekrarlı parola girişi açık.
* [x] **P0-05 ISO üretim zincirini kur:** `iso/build-iso.sh` hazır kernel, initramfs ve rootfs girdileriyle hibrit BIOS/UEFI ISO ve SHA-256 çıktısı üretir. `scripts/09-verify-phase4-iso.sh` ile derlenen `6.16.1-noxos` çekirdeği, Bölüm 8 `systemd 257.8` kökü ve hedef araç initramfs'i üzerinden üretilen `1.5 GB` `noxos-systemd-test.iso` (SHA-256 doğrulamalı) QEMU SeaBIOS ve OVMF'de açılarak `systemd`'ye geçti (`NOXOS_SYSTEMD_LIVE_OK`), OverlayFS'e yazdı ve iki farklı makine kimliği üretti. Masaüstü katmanı doğrulamaları Faz 7-9 kapsamındadır.
* [ ] **P0-06 Live mount devrini doğrula:** `iso/live-init.sh` mount hatalarını denetler ve medya, SquashFS ve OverlayFS dayanaklarının yanı sıra `/dev`, `/proc`, `/sys` ve `/run` bağlarını yeni köke devreder. QEMU SeaBIOS ve OVMF testleri canlı köke ulaştı, OverlayFS'e yazdı ve sanal makineyi kapattı; ayrıca `iso/test-live-init-errors.sh` ile `vmlinuz-6.16.1-noxos` üzerinde eksik `filesystem.squashfs` hata mesajı ve kurtarma kabuğu QEMU BIOS'ta doğrulandı. Dağıtım imajında systemd shutdown ve bozuk SquashFS kabul testleri açık.

* [ ] **P0-07 Paket yolu ve yetki politikasını doğrula:** `nox` (`packaging/nox/nox.py`) salt okunur komutları (`search`, `info`, `list`) yetkisiz, değişiklik komutlarını (`install`, `remove`, `update`) `pkexec`/`sudo` üzerinden `dnf5` ile yürütür (`--root` -> `--installroot`). Gerçek RPMDB ve hedef-kök DNF5 kabulü Faz 6'da tamamlanır.
* [ ] **P0-08 Paket güven sınırını tanımla:** Paket bütünlüğü, imza doğrulaması (`gpgcheck=1`), bağımlılık ve yol güvenliği doğrudan RPM/DNF5 (`dnf5`) katmanında yürütülür; depo anahtarı ve metadata imzası P2-05 ve Faz 6 kapsamında doğrulanır.

### P1: Çalışan sistem için entegrasyon eksikleri

* [ ] **P1-01 Kaynak ve tarif manifesti oluştur:** LFS 12.4-systemd için 90 kaynak ve yama adresi ile upstream MD5 kayıtları sabitlendi. İlk çapraz derleme girdileri SHA-256 ve aşama sırasıyla ayrıca kaydedildi. Masaüstü ve donanım profil paketleri `sources/noxos-desktop-manifest.json` içinde listelenip `verify-sources.py` doğrulamasına bağlandı; BLFS/masaüstü kaynak hashleri ve tarif çıktıları açık.
* [ ] **P1-02 Yapılandırmaları hedefe kuran katmanı tanımla:** `scripts/08-install-configs.sh` ortak sistem dosyalarını, `mimeapps.list`, `sudoers.d/10-wheel` (`0440`), `sysctl.d/99-noxos.conf`, Plymouth temasını, `--profile` (`common`/`caelestia`/`plasma`), `--nvidia` ve `--live` kapsamlarını ayrı kurar (`test_install_configs.py` geçti). Hedef systemd rootfs ve kurulu disk profillerinde çalışma doğrulaması açık.
* [ ] **P1-03 Masaüstü bağımlılıklarını tamamla:** Hyprland/Caelestia sürümleri ve QML/CLI sözleşmeleri sabitlenmeli. Yapılandırmaların kullandığı `wl-clipboard`, `rofi`, `wlogout`, `qt6ct`, `qdbus6` ve polkit agent paketleri tariflere eklenmeli. Discover için DNF/RPM ile uyumlu PackageKit backend'i, servis ve yetki akışı doğrulanmalı.
* [ ] **P1-04 Kısayolları tek kaynaktan yönet:** `configs/hyprland/hyprland.conf` içindeki çift `Super+Shift+S` çakışması giderildi (`Print` ve `Super+Print` ekran görüntüsü, `Super+Shift+S` yalnız scratchpad; XWayland `force_zero_scaling = true` eklendi) ve `noxos-welcome.py` kısayol listesi eşlendi. Gerçek masaüstü profillerinde tuş davranış testi açık.
* [ ] **P1-05 Dinamik temayı tamamla:** `configs/caelestia/caelestia-env.sh` için `swww` daemon hazır olma beklemesi, `current-wallpaper` oturum kalıcılığı ve eksik araç/parametre hata korumaları eklendi (`test_caelestia_env.py` sahte ikililerle geçti). `configs/matugen/` şablonları, varsayılan `hyprland/colors.conf` ve `kitty/colors.conf` hedefleri `08-install-configs.sh` içine bağlandı. Gerçek Hyprland oturumunda çalışma testi açık.
* [ ] **P1-06 Welcome yaşam döngüsünü tamamla:** `installer/noxos-welcome.py` profil algılama, eksik araç/yetki/çevrimdışı hata yönetimi ve `--autostart` durum dosyası (`welcome.done`) desteği eklendi (`test_installer.py` ile mock ve izole testler geçti). Gerçek oturum içi DNF5/Flatpak/Discover testi açık.
* [ ] **P1-07 Firmware ve 32-bit kabulünü somutlaştır:** Firmware dizininin varlığı yükleme kanıtı değildir. Erken mikrokod, gerekli çekirdek seçenekleri, GPU sürücüleri ve Flatpak 32-bit runtime/uyumlu kernel desteği seçilen cihazlarda test edilmeli.

* [ ] **P1-08 DNF5/RPM işlem bütünlüğünü doğrula:** Bozuk veritabanı, eşzamanlı işlem, dosya çakışması, güncellemede eski dosyalar, config korunması ve kesilen işlem sonrası geri alma `dnf5`/`rpm` katmanında Faz 6 testleriyle doğrulanmalı.
* [ ] **P1-09 Faz 3-4 derleme grafiğini tamamla:** Bölüm 6 ve 7 geçici paket tarifleri eklendi. Bölüm 8'in 79 paketi `final-system-order.txt` içinde doğrulanmış arşivlerle sıraya alındı. Python, Ninja ve Meson, systemd'den önce geliyor. Nihai paket tarifleri ve BLFS grafiği açık.
* [x] **P1-10 Flathub işlem sonucunu doğrula:** `flathub.setup.sh` açık `--system` ve `--user` kapsamları kullanır ve `remote-add` hatasının çıkış kodunu korur. Ayrı test depolarında gerçek Flatpak 1.14.6 ile iki kapsam, yeniden çalıştırma, bağlantı kesintisi ve bozuk depo tanımı doğrulandı. Eksik Flatpak komutu da başarısız çıktı verdi.
* [ ] **P1-11 NVIDIA yaşam döngüsünü planla:** `configs/etc/environment.d/nvidia-wayland.conf` içindeki değişkenler yalnız uygun donanım/profilde uygulanmalı. Kernel ABI'si, modül kurulumu/yeniden derlemesi, initramfs yenilemesi, suspend/resume servisleri ve VRAM saklama koşulları ayrı kabul testleriyle ele alınmalı.

### P2: Yayın ve kullanıcı deneyimi eksikleri

* [ ] **P2-01 Gerçek Plymouth temasını üret:** `configs/etc/plymouth/plymouthd.conf` ile `configs/plymouth/noxos/` (`noxos.plymouth`, `noxos.script`, `logo.png`) tema tanımı ve `08-install-configs.sh` kurulumu eklendi. Gerçek Plymouth eklentisiyle initramfs'e gömme, `quiet splash` boot ve metin fallback testi açık.
* [ ] **P2-02 Terminal ve font dağıtımını tamamla:** `configs/starship/starship.toml` içinde `[palettes.noxos]` ve `surface = "#313244"` tanımlandı; `configs/kitty/` (`kitty.conf`, `colors.conf`) ve `configs/fastfetch/noxos.ascii` logosu `08-install-configs.sh` ile `/etc/xdg` ve `/etc/skel` kurulumuna bağlandı. Font/görsel lisansları ve gerçek sistemde terminal çıktısı testi açık.
* [ ] **P2-03 Test ve yayın kapılarını ekle:** CI'da her shell dosyasını ayrı denetle; live-init, servisler, iki profil, iptal/hatalı disk, çevrimdışı kurulum ve kurulu diskin USB olmadan boot testlerini ekle. Başarısız testte ISO yayınlanmamalı.
* [x] **P2-04 Dokümanları gerçek durumla eşitle:** README dizin ağacı mevcut dosyalarla eşlendi. Performans sayıları ve kapsamı kanıtlanmamış donanım iddiaları kaldırıldı. Test ISO'sunun durumu ve dağıtım hedefleri yol haritasıyla eşleştirildi.
* [ ] **P2-05 Güncelleme ve yayın bakımını tanımla:** Paket/metadata imzaları, anahtar değişimi, depo kanalları, kernel güncellemesi sonrası yeniden boot, kurtarma ve geri dönüş senaryoları için sorumluluk ve kabul testleri belirlenmeli.

## Son Taramada Eksik Kalan Plan Tanımları

Bu bölüm uygulamada yapılmamış işleri tekrar saymaz; önceki planda bulunmayan gereksinimleri ve yeterince netleşmemiş kararları tamamlar. Tüm maddeler açık işlerdir; plana eklenmeleri uygulandıkları anlamına gelmez.

### Gereksinimler ve alınması gereken kararlar

* [ ] **K-01 Kurucu altyapısı:** NoxOS grafik kurucusu için Calamares seçildi. Qt6 yığını iki hedef masaüstüyle ortak, KPMcore tabanlı bölümleme ve rootfs kopyalama modülleri ISO mimarisine uyuyor. Anaconda'nın Blivet/Kickstart yığını ek entegrasyon gerektiriyor. Özel motorun disk işlemleri, geri dönüş ve çeviri akışları ayrıca yazılmalıydı. Sürüm ve paket grafiği, markalama, DNF5 profil kurulumu, initramfs/GRUB ve disk güvenliği kabulü açık. Python önizlemesi geliştirme tanılaması olarak kalır. [Calamares modülleri](https://github.com/calamares/calamares/blob/calamares/src/modules/README.md) · [Anaconda mimarisi](https://rhinstaller.github.io/anaconda-addon-development-guide/sect-anaconda-addon-architecture.html)
* [ ] **K-02 Türkçe kapsamı:** Kurucu, Welcome, canlı oturum, masaüstü ve NoxOS'a özel yardım/hata metinleri için çeviri envanteri oluştur. Seçilen bileşenlerin Türkçe katalogları, `tr_TR.UTF-8`, Türkçe Q/F klavye, tarih/sayı biçimleri, fontlar ve offline dil paketleri tanımlansın. Çeviri eksiklerinde fallback açık olsun; tam Türkçe desteği ancak ekran ve hata akışları test edilince ilan edilsin.
* [ ] **K-03 Disk seçim ekranı:** Aygıt yolu, model, kapasite, mevcut bölümler ve işletim sistemi bilgileri gösterilsin. Canlı medya, bağlı/kullanımda diskler ve yetersiz alan ön kontrolde ele alınsın; seçilen disk kimliği yazma öncesinde yeniden doğrulansın. Bölüm planı önce/sonra görünümüyle ve silinecek verileri açıkça belirten onayla sunulsun.
* [ ] **K-04 Bölümleme modları:** Mevcut sistemin yanına kur, seçilen bölümü değiştir, tüm diski kullan ve elle bölümle seçenekleri için desteklenen dosya sistemleri, mount noktaları, EFI/boot/swap kuralları tanımlansın. Uygun olmayan aygıt veya dosya sisteminde seçenek açıklamayla devre dışı olsun; bölüm küçültme ancak desteklenen ve doğrulanmış koşullarda önerilsin.
* [ ] **K-05 Dual-boot koruması:** Windows/Linux algılama, boş alan kullanımı, BitLocker ve hibernation/Fast Startup denetimi tanımlansın. Riskli durumda kurucu korumaları otomatik aşmasın; kullanıcıya gerekli hazırlık açıklansın. Mevcut EFI bölümünün biçimlendirilmemesi, Windows Boot Manager ve diğer boot girdilerinin korunması, yeni NoxOS girdisi ve boot sırası politikası açık olsun. Kabul testi, kurulum ve sonraki güncelleme sonrasında iki sistemin de ayrı ayrı açılmasıdır.
* [ ] **K-06 Erişilebilirlik:** Kurucu, Welcome ve canlı kurulum kısayolunda klavye ile tam kullanım, görünür odak, ekran okuyucu, metin ölçekleme ve kontrast testleri tanımlansın. Hata ve silme uyarıları yalnız renkle anlatılmasın; küçük ekran/HiDPI görünümünde seçim ve onay kontrolleri erişilebilir kalsın.
* [ ] **K-07 Minimum sistem gereksinimleri:** Live Hyprland, kurulu Caelestia/Plasma ve derleme ortamı için ayrı RAM, disk/boş alan, CPU ve grafik gereksinimleri ölçülsün. Offline profil/paketlerin alanı ve RAM overlay sınırı hesaba katılsın; kurucu eşikleri test sonuçlarından türetsin. Ölçüm yapılmadan sayısal minimum veya RAM/FPS iddiası yayınlanmasın.
* [ ] **K-08 Günlük gizliliği:** Parola, şifreleme sırrı, anahtar/token ve benzeri gizli bilgiler günlüğe veya komut satırına yazılmasın. Kurulum günlüğünün erişim izinleri, saklama/temizleme süresi ve dışa aktarım yeri tanımlansın; kullanıcı onayıyla paylaşılacak günlüklerde kişisel bilgiler ve aygıt kimlikleri ayıklansın. Hata raporu kendiliğinden dış servise gönderilmesin.
* [ ] **K-09 Kurulum bitişi:** Kopyalama, hesaplar, yapılandırma ve bootloader adımları doğrulanmadan başarı ekranı gösterilmesin. Başarıdan sonra masaüstünde kal ve yeniden başlat seçenekleri sunulsun. Güvenli unmount/senkronizasyon ve uygun aşamada USB çıkarma bildirimi tanımlansın; yazma sürerken medyayı çıkarması istenmesin. Başarısız kurulumda hata ve günlük erişimi açıkça gösterilsin.

### Mevcut genel maddelerde netleştirilecek ayrıntılar

* [ ] **K-10 Root/sudo politikası:** İlk kullanıcının yönetici yetkisi, root hesabının kilitli/parolalı durumu, sudo/polkit kuralları ve parola kabul koşulları kararlaştırılsın. Live oturumda kurulum için gereken yetki, kurulu sistemden ayrı olsun. Gizli/tekrarlı giriş, boş veya uyuşmayan parola, yetkisiz işlem ve live ayrıcalıklarının kurulu sisteme taşınmaması test edilsin.
* [ ] **K-11 Kurtarma kapsamı:** Genel kurtarma hedefini, eski kernel seçimi, bootloader onarımı, dosya sistemi tanılama ve yarım güncellemeden kurtarma senaryolarına ayır. Hangi araçların gerekli olduğu ve değişiklik öncesi kullanıcı onayı tanımlansın; bozuk sistemi otomatik olarak biçimlendiren veya kontrolsüz yazan akış olmasın. Ayrı live kurtarma modu O-02 ile kararlaştırılır.
* [ ] **K-12 İlk sürüm ve bakım sahipliği:** İlk yayının zorunlu özelliklerini, sonraya bırakılan seçenekleri, desteklenen profil/donanımları ve bilinen sorunları yaz. Her teslimatın test/yayın sorumlusu, sürüm/depo kanalı ve güncelleme-kurtarma bakımı tanımlansın. Zorunlu kabul testi geçmeyen özellik release kapsamına tamamlanmış olarak alınmasın.
* [ ] **K-13 İmaj temizliği ve benzersiz kimlik:** ISO/kurulu rootfs için sonlandırma adımı tanımla; live oturum günlükleri, geçici/runtime dosyaları ve derleme ortamına ait gizli veriler dağıtılmasın. `machine-id` ve varsa SSH sunucu anahtarlarının her kurulumda benzersiz oluşturulma zamanı belirlensin; aynı imajdan kurulan makineler ortak kimlik veya anahtar taşımamalı. İşlem yalnız belirlenmiş staging/hedef kökünde yapılsın. Kabul testi, aynı imajdan iki ayrı sanal diske kurulumda farklı kimlikler, varsa farklı sunucu anahtarları ve dağıtılmaması gereken verilerin yokluğudur.
* [ ] **K-14 Kurulum iptali ve güç kesintisi:** İşlem motorunda yazma öncesi ve geri alınamayan bölümleme/biçimlendirme aşamaları ayrıştırılsın. İptal yalnız tanımlı güvenli noktalarda yürütülsün; diske yazıldıktan sonra eski verilerin otomatik geri getirileceği vaat edilmesin. Elektrik kesilmesi veya işlem hatasında kalan durumun tanınması, kontrollü temizleme ve tekrar kurulum/kurtarma yönlendirmesi tanımlansın. Kabul testi, kopyalama/bootloader gibi aşamalarda kesinti ve her iptal sınırının ayrı sanal disklerde denenmesi; yanlış başarı mesajı ve kontrolsüz ek yazma olmamasıdır.
* [ ] **K-15 Güvenlik bakımı ve destek süresi:** Paket güvenlik açığı/CVE takibi, sorumlu kişi/rol, önem derecesine göre değerlendirme ve acil yama süreci tanımlansın. Düzeltilmiş paket test/imza kapılarından geçsin; etkilenen sürümler ve güncelleme/kurtarma yolu duyurulsun. Sürüm/depo kanallarının destek süresi ve desteğin sona erme politikası açıklansın; ölçülmemiş müdahale süresi taahhüdü verilmesin. Kabul testi, örnek bir güvenlik bildiriminin değerlendirmeden imzalı güncellemeye ve kullanıcı duyurusuna kadar izlenebilmesidir.
* [ ] **K-16 Tek görev ve kanıt kaydı:** Öncelik listesi, K/O gereksinimleri ve fazlarda aynı işi tekrar eden maddeler eşlensin. Her uygulama işi tek kanonik kimlik, durum, bağımlılık, sorumlu ve kabul testi/kanıt kaydı taşısın; fazlar aynı işi yeniden tamamlandı işaretlemek yerine bu kayda referans versin. Birden fazla gereksinimi karşılayan işin referansları korunsun; test başarısızsa bağlı tamamlanma kaydı yeniden açılsın. Kabul testi, tekrarların eşlenmesi ve her tamamlandı maddesinin tek güncel uygulama/test kaydına bağlanmasıdır.

### Kapsam kararı onaylanan ek özellikler (İlk sürümde dahil)

Aşağıdaki seçenekler için kullanıcı onayıyla **ilk sürüme dahil etme** kararı kaydedildi; her biri kendi bağımlılıkları ve kabul testleriyle uygulanır.

* [ ] **O-01 LUKS2 şifreleme kararı (Dahil):** `cryptsetup` ve `lvm2`/`dm-crypt`, kernel desteği (`CONFIG_DM_CRYPT`, AES/XTS), Calamares `enableLuksAutomatedPartitioning: true`, initramfs kilit açma, `crypttab`/`fstab`, şifreli root/swap ve hibernation kapsamı birlikte uygulanır. Yanlış parola, yeniden boot, güncelleme ve kurtarma testleri yapılır; şifreleme sırrı loglara yazılmaz.
* [ ] **O-02 Live kurtarma modu kararı (Dahil):** GRUB `NoxOS Live (Rescue Mode)` (`noxos.rescue=1 systemd.unit=rescue.target`) üzerinden açılır; tanılama araçları, mevcut disklerin varsayılan salt okunur erişimi ve onarım için açık onay uygulanır. Kurucu otomatik açılışı bu modda çalışmaz; bootloader ve dosya sistemi onarımı ayrı sanal disklerde test edilir.
* [ ] **O-03 Güvenli grafik modu kararı (Dahil):** GRUB `NoxOS Live (Safe Graphics)` (`noxos.safe_graphics=1`) üzerinden sorunlu GPU için test edilmiş `DRM_SIMPLEDRM` / alternatif oturum akışı sağlanır. `nomodeset` tek başına Hyprland uyumluluk çözümü kabul edilmez; DRM/KMS ihtiyacı dikkate alınır ve desteklenmeyen GPU'da anlaşılır tanılama sunulur.
* [ ] **O-04 Boot sırasında medya bütünlüğü kararı (Dahil):** ISO içinde `live/filesystem.sha256` manifesti ve GRUB `Verify Media Integrity` (`noxos.verify=1`) girdisi bulunur; `iso/live-init.sh` SquashFS montajı öncesi `sha256sum -c` kontrolü yapar ve bozuk medyada kurtarma kabuğuna düşer. Bütünlük kontrolü ile GPG/Secure Boot imzasının kaynağı doğrulaması ayrı doğrulanır.
* [ ] **O-05 Windows yanına kurulum kararı (Dahil):** Kurucuda "Windows'un yanına kur" ayrı ve varsayılan öneri olarak sunulur. Calamares/KPMcore mevcut NTFS bölümünü `ntfs-3g` araçlarıyla (`ntfsresize`) küçültür, boşalan alana NoxOS (ve istenirse LUKS2) kurar. Mevcut EFI Sistem Bölümü biçimlendirilmez; Windows Boot Manager korunur, GRUB `os-prober` ile Windows girdisini bulur ve NoxOS girdisi boot sırasına eklenir. Kurucu BitLocker, Fast Startup/hibernation ve kirli NTFS durumunu algılarsa küçültmeyi reddeder ve kullanıcıya Windows tarafında yapılacak hazırlığı açıklar. Küçültme öncesi yedek uyarısı ve değişikliğin önizlemesi (önce/sonra bölüm haritası) zorunludur. Secure Boot açıkken `shim`/MOK kaydı Windows önyüklemesini bozmamalıdır. Kabul testi: OVMF altında gerçek bir Windows imajıyla kurulum, ardından hem Windows'un hem NoxOS'un ayrı ayrı açılması, kernel güncellemesi sonrası da tekrar. Bağımlılıklar: K-03, K-04, K-05, O-01, Secure Boot.

## Tarama Bulguları: Hatalar ve Öneriler (3 Aralık 2026)

Bu bölüm Antigravity oturum kayıtlarının, yerel testlerin ve ilk GitHub Actions koşularının taranmasından çıkan bulguları listeler. Bulgular henüz çözülmedi; K-16 kapsamında her biri tek görev kimliğiyle izlenir. Nedeni doğrulanmamış olanlar açıkça belirtilmiştir.

### Hatalar

* [x] **H-01 Faz 5 VM testi başarısız (`nft` SIGILL):** Neden doğrulandı: GMP derleme makinesinin işlemcisine (BMI2/ADX) göre derlenmişti ve QEMU taban işlemcisinde `nft` `libgmp` içinde çöküyordu. `scripts/05-prepare-final-system.sh` GMP tarifine `--host=none-linux-gnu` ekler; yerel kökte GMP jenerik yeniden derlendi (`libgmp` içinde `mulx/adcx/adox` yok). `iso/test-phase5-services.sh` BIOS ve UEFI'de geçti (yerel WSL, TCG, 3 Aralık 2026). Aynı sınıftan ikinci hata `libffi`'de çıktı: LFS tarifi `--with-gcc-arch=native` kullanıyor ve çıktı AVX komutları içeriyordu (NetworkManager SIGILL verdi); tarif `--with-gcc-arch=x86-64` ile jenerik derlenecek şekilde düzeltildi. Üçüncü hata test betiğindeydi: `mkfs.exfat -V` sürüm yazıp sıfır olmayan kodla çıkıyor, kontrol çıktıyı doğrulayacak şekilde düzeltildi. CI'da aynı testin geçmesi ve başka işlemcide doğrulama açık (T-03).
* [ ] **H-02 `build-system.yml` uçtan uca doğrulanmadı:** İlk koşu build kullanıcısı UID'si çakışmasıyla (düzeltildi), ikinci koşu `ftp.gnu.org` bağlantı zaman aşımıyla (1 saat 8 dakika kayıp) düştü. Kaynak indirme artık `scripts/fetch-sources.sh` ile kısa zaman aşımı, yeniden deneme ve `ftpmirror.gnu.org`/`mirrors.kernel.org` yedekleriyle yapılıyor, adımlara 20 dakikalık sınır kondu. Kalan varsayımlar test edilmedi: `docbook-xml`/`xsltproc` bağımlılıkları, runner disk alanı, 6 saatlik iş sınırı, artifact boyutu ve QEMU testinin KVM'siz süresi. Kabul: tüm işler tek koşuda başarıyla biter.
* [ ] **H-03 Faz 5 hedef kök kopyalama hatası:** Antigravity günlüğündeki `cp: cannot overwrite non-directory '/./bin'` hatası `ntfs-3g` aşamasındaydı. `build-phase5-chroot.sh` artık `/bin`, `/sbin` ve `/lib` çıktılarını `/usr` altına birleştiriyor. Mevcut yerel kökte `/bin`, `/sbin`, `/lib` sembolik bağ olarak duruyor, kayıtlı 383 dosyanın hepsi diskte var ve hata günlüklerde yok (4 Aralık 2026). Temiz kökten yeniden çalıştırma henüz yapılmadı; kabul: `10-build-phase5.sh` temiz kökte hatasız tamamlanır (CI).
* [x] **H-04 Testler yalnızca Linux'ta geçiyor:** `scripts/test_install_configs.py` içindeki POSIX simge bağı gerektiren üç test Windows'ta atlanıyor (`skipIf`), WSL ve CI'da çalışıyor. Windows'ta 5 testten 3'ü atlanarak geçiyor, WSL'de 5/5 geçiyor.
* [ ] **H-05 Faz 5 kapsamı planla uyuşmuyor:** `10-build-phase5.sh` yalnızca 12 paketi derliyor; D-Bus, polkit, NetworkManager, iwd, firewalld, CUPS, UPower, PipeWire, udisks2, linux-firmware, mikrokod, cryptsetup/lvm2 ve shim için derleme tarifi yok. Roadmap bu maddeleri `[ ]` bırakıyor (doğru), ancak CI'ın ürettiği ISO yalnızca konsollu tabandır. **Güncelleme (6 Aralık 2026):** kapsamın büyük kısmı derlendi ve VM testinde doğrulandı (bkz. Faz 5 durumu); kalan: `cups`, `sane`, NVIDIA, CI'da çalıştırma ve ISO'ya girişi (T-01).

### Öneriler

* [ ] **T-01 BLFS derleme grafiği (en büyük boşluk):** Sıra: Faz 5'in kalanı → Faz 6 (`rpm`, `libsolv`, `librepo`, `dnf5`, `flatpak`) → Faz 7 grafik yığını (Mesa, Qt6, Hyprland, Quickshell, Caelestia, SDDM, Plasma) → Calamares. Her paket için manifest girdisi, SHA-256, bağımlılık ve test kaydı.
* [ ] **T-02 Ara kökleri saklama:** `build-system.yml` kökü 3 gün saklanan artifact olarak taşıyor. Toolchain ve temel sistem kökleri release varlığı veya cache olarak tutulursa her düzeltmede 4 saatlik Faz 4 yeniden çalışmaz.
* [ ] **T-03 İşlemci taban politikası:** Dağıtılacak ISO için x86-64 taban seviyesi (ör. x86-64-v2) belirlenip `-march=native` benzeri her optimizasyon taranmalı; boot testleri taban işlemcide (`qemu64`) ve bir yeni işlemcide ayrı çalışmalı.
* [ ] **T-04 CI'da KVM:** QEMU testleri `accel=tcg` sabit kodlu. Runner'da `/dev/kvm` açılıp hızlandırma seçilebilir yapılırsa (`NOXOS_QEMU_ACCEL`) testler hızlanır; TCG yedek olarak kalır.
* [ ] **T-05 Secure Boot anahtarları:** İmzalama anahtarları depoya girmez; CI'da GitHub secrets ile verilir, OVMF testi test anahtarlarıyla ayrı kaydedilir. Anahtar değişimi O-05 ve P2-05 ile birlikte planlanır.
* [ ] **T-06 Helium paketleme kararı:** Manifestte `build: custom` olan Helium için derleme yerine upstream ikili sürümünü RPM olarak yeniden paketleme seçeneği, lisans ve sandbox gereksinimleri değerlendirilmeli (upstream çıktı biçimi **doğrulanmadı**).
* [ ] **T-07 Yayın kapısı:** Workflow başarısızlıkta ISO yayınlamıyor (yalnızca artifact). Release etiketi, Faz 9 matrisinin geçmesine ve H-01..H-05'in kapanmasına bağlanmalı.

## Faz 0: Sabitlenmiş Kapsam ve Derleme Sözleşmesi

* [ ] LFS 12.4-systemd ve Linux 6.16.1 kaynakları x86_64 tabanı için sabitlendi. BLFS kapsamı, yayın kernel'i ve donanım kabulü açık.
* [x] Linux derleme ortamı olarak `NoxOS-LFS` adlı Ubuntu 24.04.5 WSL2 örneği seçildi. Derleme kökü `/mnt/noxos` Linux dosya sistemi üzerinde ve sıkı host doğrulaması Binutils 2.42 ile geçti. CI aynı Ubuntu sürüm ailesini kullanır.
* [ ] Kaynak/paket/yama manifestlerini ve güven doğrulamasını tanımla; eksik veya hash/imzası yanlış kaynak derlemeyi durdursun.
* [ ] Tarif başına kaynak, bağımlılık, build/install prefix'i, çıktı paketi, lisans ve test kaydını tanımla.
* [x] İlk teslimatlar ve kabul ölçütleri ayrıldı. Temel rootfs kendi çekirdeğiyle VM konsoluna açılır. Paket yönetimi izole hedefte imzalı RPM depo işlemlerini geçer. Minimal ISO SeaBIOS ve OVMF'de canlı konsola ulaşır. Masaüstü profilleri yeni kullanıcıyla çevrimdışı oturum açar. Kurulu sistem ISO çıkarıldıktan sonra sanal diskten açılır.
* [x] Live ISO UEFI (`x86_64-efi`) + BIOS (`i386-pc`) hibrit önyükleme destekler. Hedef disk kurulumu UEFI ve BIOS hedefler; **Secure Boot açık/desteklenecek** (`shim` + imzalı GRUB EFI + imzalı Linux çekirdeği/modülleri, MOK/anahtar kaydı ve OVMF Secure Boot testi Faz 5/8/9 kapsamındadır).

**Geçiş koşulu:** Sürüm/kaynak manifesti, seçilmiş Linux ortamı ve her teslimatın test edilebilir çıktısı olmadan Faz 2 derlemesine başlanmaz. İlk sürüm için Secure Boot (açık) ve `O-01`–`O-04` kararları kaydedildi; grafik kurucu uyarlaması K-01 ve K-12 kabul ölçütleriyle tamamlanır.

## Faz 1: Host Geliştirme Ortamı ve İzolasyon

* **Host doğrulama:** Uygulama ve test kanıtı için P0-01'e bakın. Derleme ortamının ve kaynak manifestinin seçimi Faz 0 kapsamındadır.
* **Derleme kökü:** `01-prepare-env.sh init` LFS'nin birleşik `/usr` düzenini ve kullanıcı sahipliğini hazırlar. `shell` temiz ortamı ayrıcalıksız kullanıcı olarak başlatır. CI, Ubuntu 24.04 üzerinde test edilmiş host sürümlerini zorunlu tutar.
* [x] **İzole Derleme Ortamı:**
  * [x] Ubuntu 24.04.5 WSL2 Linux dosya sistemi.
  * [x] Ayrıcalıksız `noxos` kullanıcısı ve kullanıcı profil dosyalarını yüklemeyen temiz derleme kabuğu.
  * [x] `/mnt/noxos`, `/mnt/noxos/sources` ve `/mnt/noxos/tools` dizinleri hazırlandı.
  * [x] `NOXOS_TGT=x86_64-noxos-linux-gnu`, `LC_ALL=POSIX`, `MAKEFLAGS="-j$(nproc)"` ile çapraz derleme başlatıldı.

**Geçiş koşulu:** Hazırlık, yönetici dizin/sahiplik adımı ve sınırlı kullanıcı derleme adımı olarak ayrılır. `01-prepare-env.sh` export'larının ayrı süreçten çağıran shell'e dönmediği dikkate alınır; temiz ortam ve kullanım biçimi belgelenir. Host kontrolü hatalı fixture'da başarısız, uygun Linux ortamında başarılı çıkış üretir.

## Faz 2: Cross-Toolchain (Çapraz Derleme Araçları)

`scripts/02-build-toolchain.sh`, LFS 12.4-systemd Bölüm 5 sırasını kaynak manifestinden okuyarak uygular. Binutils ve GCC ana makinede çalışan çapraz araçlardır ve `/tools` altında kalır. Çekirdek API başlıkları, Glibc ve Libstdc++ hedef köke kurulur. Başarılı aşamalar, günlükleriyle birlikte `sources/.toolchain` altında kaydedilir. Çapraz derleme geçişi, hedef ELF başlıkları, yükleyici, kütüphane çözümleme ve örnek C/C++ programlarıyla doğrulanır.

* [x] **Binutils (Pass 1):** Binutils 2.45 `/mnt/noxos/tools` altına kuruldu. `x86_64-noxos-linux-gnu-ld` ve `readelf` derleme kullanıcısıyla çalıştırıldı.
* [x] **GCC (Pass 1):** GCC 15.2.0 hedef üçlüsü için kuruldu. Çapraz C ve C++ derleyicilerinin ürettiği nesneler `readelf` ile ELF64 x86-64 olarak doğrulandı.
* [x] **Linux API Headers:** Linux 6.16.1 başlıkları hedef `/usr/include` altına kuruldu. `linux/version.h` ve `asm/unistd.h` doğrulandı.
* [x] **Glibc:** Geçici Glibc 2.42 kuruldu. Çapraz C programı, `/lib64/ld-linux-x86-64.so.2` hedef yorumlayıcısı ve `/mnt/noxos/usr/lib/libc.so.6` ile çalıştı. Nihai Glibc ve yerel ayarlar Faz 4 kapsamındadır.
* [x] **Libstdc++ (Pass 1):** Libstdc++ hedef köke kuruldu. Çapraz C ve C++ programları ELF64 x86-64 olarak doğrulandı. Başlangıç nesneleri, yükleyici, Glibc ve Libstdc++ `/mnt/noxos` içinden kullanıldı. İki program çalıştı.

**Geçiş koşulu:** Derleme sırası tarif manifestinde sabittir. Çapraz araçlar yalnız hedef prefix'lere kurulur; örnek C/C++ çıktılarının mimarisi, dinamik bağlayıcısı ve bağımlılıkları hedef sisteme aittir. Başarısız tarif geçişi durdurur; host dizinlerine kurulum yapılmaz.

## Faz 3: Geçici Araçlar ve Chroot İzolasyonu

`temporary-tools-order.txt` Bölüm 6 çapraz araç sırasını kaydeder. `03-build-temporary-tools.sh` hedef dosyaları ve bağımlılıklarını denetler. `04-enter-chroot.sh` ayrı mount ve PID namespace içinde Bölüm 7 tariflerini çalıştırır. Bu aşamanın geçişi, hedef `/usr` ile yerel derleme ve PTY testinin çalışmasıyla doğrulanır.

* [x] **Geçici Çapraz Araçlar:** Bölüm 6'daki 17 araç, Binutils ve GCC Pass 2 dahil, `/mnt/noxos` altında kuruldu. Her aşamanın hedef yükleyici, bağımlılık ve sürüm testi `sources/.temporary-tools` altında kaydedildi.
* [x] **Sanal Çekirdek Dosya Sistemleri:** `/dev` ve `/run` için ayrı tmpfs, `/proc` için ayrı PID namespace ve salt okunur `/sys` kuruldu. PTY hedef ortamda açıldı. Dış namespace, hedef mount'larını görmüyor.
* [x] **Chroot Ortamına Geçiş:** Temiz hedef `PATH` içinde C programı derlendi ve çalıştırıldı.
* [x] **FHS ve Temel Dosyalar:** Birleşik `/usr` düzenindeki `/bin` ve `/sbin` ile `/var`, `/etc`, `/root`, `/home` kullanılarak Bölüm 7 derlemesi çalıştı.

* [x] **Chroot içi geçici paketler:** Gettext, Bison, Perl, Python, Texinfo ve Util-linux LFS Bölüm 7 sırasıyla kuruldu. Altı aşama ve son çalışma testi başarıyla tekrar doğrulandı.
* [x] **Mount ve ortam sözleşmesi:** Chroot ayrı mount ve PID namespace kullanır. Başarılı çalıştırma ve kontrollü hata sonrasında dış namespace'te bağ kalmadı. Hata kodu korundu ve yeniden giriş çalıştı. Faz 4 açılışında dosya sahipliği hedef içinde `root` hesabına geçirildi. Bölüm 7 tekrar çalıştığında tamamlanmış paketler doğrulanıp atlandı.

**Geçiş koşulu:** Geçici araçlar chroot içinde host araçlarına/kitaplıklarına yaslanmadan çalışır. Montajlar oluşturulup kaldırılabilir; kesilen derleme güvenli biçimde aynı aşamadan sürdürülebilir.

## Faz 4: Nihai Temel Sistem Paketleri

`05-prepare-final-system.sh` sabit LFS r12.4 ve jhalfs revizyonlarından 79 tarif üretir, arşiv adlarını manifestle karşılaştırır ve Bash sözdizimi kontrolü yapar. `04-enter-chroot.sh --build-final` hedef içi kurulumu sürdürür. Tarif hashi, paket ve test günlükleri ile değişen hedef dosyalar `sources/.final-system` altında kaydedilir. Bu kayıtlar RPM sahiplik geçişinin girdileridir. RPM oluşturma ve geliştirici test günlüklerinin kabulü ayrı doğrulanır.

* [x] **Kalıcı Toolchain:** `Binutils (Final)`, `GMP`, `MPFR`, `MPC`, `GCC (Final C/C++)`, `Glibc (Final)` (`glibc`, `binutils`, `gmp`, `mpfr` upstream testleriyle geçti; `gcc` `--testsuite 0` ile derlenip bağlayıcı/CRT testini geçti, tam GCC test paketi Faz 9'a bırakıldı).
* [ ] **Güvenlik ve Kimlik:** `Shadow` tamamlandı (PAM'lı, 6 Aralık 2026); `Sudo` ve `Linux-PAM`/`Polkit` Faz 5'te kuruldu.
* [ ] **Ağ & SSL:** `OpenSSL` tamamlandı; `Curl` 8.23.0 (OpenSSL) Faz 5'te kuruldu ve VM testinde doğrulandı; `CA-Certificates` (Mozilla paketi) ve `Git` 2.50.1 de Faz 5'te kuruldu; `Wget` açık.
* [x] **Temel Sistem Araçları:** `Coreutils`, `Diffutils`, `Findutils`, `Gawk`, `Grep`, `Gzip`, `IPRoute2`, `Kmod`, `Make`, `Patch`, `Tar`, `Util-linux`, `E2fsprogs`, `Procps-ng`, `Vim`.

* [x] **Tam temel paket grafiği:** Bölüm 8'in 79 paketi `systemd 257.8`, Python/Meson/Ninja dahil eksiksiz kuruldu (`/mnt/noxos/sources/.final-system/verified`).
* [ ] **Paketlenebilir kurulum:** 79 aşamanın `.files` kayıtlarından `packaging/rpm/generate_base_specs.py` ile 79 RPM spec ve `50.441` tekil dosya manifesti üretildi; gerçek RPMDB sahiplik bootstrap'ı Faz 6 kapsamında açık.

**Geçiş koşulu:** Nihai toolchain ve temel kullanıcı alanı geçici `$NOXOS/tools` dizinine ihtiyaç duymadan çalışır. Bağlayıcı/ELF ve paket testleri, hedef dosya manifesti ve tarif günlükleri incelenebilir.

## Faz 5: Init, Çekirdek, Donanım ve Sistem Servisleri

**Durum (6 Aralık 2026):** Faz 5'in tüm zorunlu paketleri yerel WSL kökünde derlendi ve `iso/test-phase5-services.sh` 13 kontrolün tamamını BIOS ve UEFI'de geçti (`base`, `dbus`, `glib`, `iwd`, `networkmanager`, `tools`, `audio`, `pam`, `polkit`, `storage`, `power`, `firewall`, `system`). Eklenenler: `cmake`, `json-c`, `popt`, `libaio`, `lvm2`, `cryptsetup`, `libpng`, `freetype`, `libdrm`, `libevdev`, `xkeyboard-config`, `libxkbcommon`, `plymouth`, `efivar`, `efibootmgr`, `shim`, `git`, `ca-certificates` (Mozilla paketi), `bluez`, `brightnessctl`, `linux-pam`, `duktape`, `polkit`, `libgudev`, `libatasmart`, `libbytesize`, `keyutils`, `libnvme`, `libblockdev`, `udisks2`, `upower`, `power-profiles-daemon`, `gobject-introspection`, `pygobject`, `dbus-python`, `python-nftables`, `firewalld`, `linux-firmware` (Wi-Fi, Bluetooth, Intel/AMD GPU, AMD mikrokodu alt kümesi), `wireless-regdb`, `intel-ucode`; `shadow` ve `systemd` PAM'lı yeniden derlendi, `glib` introspection açık yeniden derlendi, `NetworkManager` polkit açık yeniden derlendi. **Bilerek açık:** `zram-generator` (Rust gerekir; kendi `noxos-zram.service` var), `cups`, `sane-backends`, `nvidia-open`/`nvidia-utils`/`egl-wayland`. Test düzeltmeleri: çıktı konsol yerine ikinci seri porta (`ttyS1`) yazılıyor, hizmet başlatmaları `timeout 60` ile, hata durumunda `diag` çıktısıyla çalışıyor.

**Durum (3 Aralık 2026):** `scripts/10-build-phase5.sh` yalnızca 26 paketi derler: `sudo`, `libmnl`, `libnfnetlink`, `libnftnl`, `jansson`, `nftables`, `libnetfilter_queue`, `luajit`, `zapret2`, `dosfstools`, `exfatprogs`, `ntfs-3g`, `pcre2`, `glib`, `ell`, `iwd`, `libndp`, `curl`, `libxml2`, `libxslt` ve `networkmanager` (kaynaklar SHA-256 ile sabit). Ağ/hostname/zram dosyaları ve `systemd-networkd/resolved/timesyncd` etkinleştirmesi `08-install-configs.sh` içinde. **Servis testi geçti (yerel):** `iso/test-phase5-services.sh` BIOS ve UEFI'de `resolved`, `timesyncd`, `networkd`, zram ve `zapret2` servislerini, `nft` tablosunu (`sudo`, `luajit`, `mkfs.exfat`, `ntfs-3g`, `mkfs.fat`) ile D-Bus sistem veriyolunu ve `gdbus` üzerinden `glib` + D-Bus birlikte çalışmasını, `iwd`'nin `mac80211_hwsim` sanal Wi-Fi aygıtını görmesini ve `NetworkManager`'ın (iwd arka ucu) bu aygıtı `nmcli` ile listelemesini doğruladı (GMP jenerik derleme sonrası, H-01). CI'da henüz doğrulanmadı ve 16 presetin servis altında testi (Faz 9) açık; bu yüzden aşağıdaki maddeler açık kalır. Faz 5'in geri kalanı 6 Aralık 2026 durumunda aşağıdaki özet paragrafında.

* [ ] **Init Sistemi & Servisler (Systemd):**
  * [ ] `systemd` (Logind, Udev, Journald).
  * [ ] `systemd-timesyncd` (NTP saat senkronizasyonu - SSL hatalarını önler).
  * [ ] `systemd-resolved` (Dinamik DNS çözümleyici).
  * [ ] `zram-generator` (Sıkıştırılmış Zstd ZRAM takas alanı - OOM donmalarını engeller). **Atlandı (6 Aralık 2026):** Rust gerekir; kendi `noxos-zram.service` aynı işi yapıyor.
  * [x] `D-Bus` & `Polkit` (Yetkilendirme motoru). **D-Bus 1.16.2 LFS Bölüm 8'de kurulu ve VM testinde doğrulandı** (sistem veriyolu, `dbus.service`, `messagebus`; BIOS ve UEFI, 4 Aralık 2026). **Polkit açık:** `pcre2` ve `glib` kuruldu (4 Aralık 2026); `duktape` ve `linux-pam` kökte yok, PAM seçilirse `shadow` ve `systemd` PAM'li yeniden derlenmeli. **Polkit 126 kuruldu ve VM testinde doğrulandı (6 Aralık 2026):** `linux-pam` 1.7.1, `shadow` ve `systemd` PAM'lı yeniden derlendi, `/etc/pam.d` (`system-auth`, `login`, `su`, `polkit-1` vb.) `pam-config` aşamasında yazılır; `su` PAM yığını ve `polkitd` eylem listesi doğrulandı. Polkit agent (Hyprland/KDE) Faz 7'de.
  * [x] `firewalld` (Ağ güvenliği ve port koruması). **`firewalld` 2.3.1 kuruldu ve VM testinde doğrulandı (6 Aralık 2026):** hizmet başlar, `firewall-cmd --state` `running` verir (nftables arka ucu; çekirdeğe `NFT_MASQ`, `NFT_REJECT`, `NFT_FIB`, `NFT_LOG`, `NFT_LIMIT`, IPv4/IPv6 tabloları eklendi). `zapret2` tablosu ile birlikte çalışma ve bölge/ön ayarlar (Faz 9) açık.
  * [ ] `CUPS` & `SANE` (Yazıcı ve tarayıcı servisleri).
* [ ] **Dosya Sistemi Birlikte Çalışabilirlik (Interoperability):**
  * [ ] `ntfs-3g` / `ntfs3` (Windows diskleri okuma/yazma).
  * [ ] `exfatprogs` & `dosfstools` (Flash bellek ve SD kart formatları).
  * [ ] `udisks2` + `Tumbler` (Otomatik USB algılama ve dosya önizlemeleri). **`udisks2` 2.10.1 kuruldu (libblockdev 3.3.1: part, loop, swap, mdraid, fs, crypto, nvme) ve `udisksctl status` VM testinde doğrulandı (6 Aralık 2026).** `Tumbler` açık.
* [ ] **Donanım, Güç ve Laptop Yönetimi:**
  * [x] `UPower` (Caelestia Shell batarya göstergesi için D-Bus servisi). **UPower 1.90.9 kuruldu, hizmet VM'de başlar (6 Aralık 2026).**
  * [x] `Brightnessctl` (Ekran parlaklığı kontrolü). **0.5.1 kuruldu (6 Aralık 2026).**
  * [x] `power-profiles-daemon` (Güç tasarrufu / performans profilleri). **0.30 kuruldu, hizmet VM'de başlar (6 Aralık 2026);** VM'de güç sürücüsü yok, gerçek donanımda profiller doğrulanmalı.
  * [ ] `systemd-logind` Lid Switch yapılandırması (Kapak kapandığında askıya alma).
* [ ] **Donanım Firmware & Çekirdek (Linux Kernel 6.x):**
  * [ ] **CPU Mikrokod:** `intel-microcode` ve `amd-ucode` (Initramfs içine gömülü). `intel-ucode` (20250512) ve `amd-ucode` (linux-firmware içinden) `/usr/lib/firmware` altına kuruldu (6 Aralık 2026); initramfs'e erken cpio olarak gömme açık.
  * [ ] **linux-firmware:** Wi-Fi (AX200/210, Realtek, Broadcom), Bluetooth ve GPU firmware'leri (`/lib/firmware`). **Kuruldu (6 Aralık 2026):** Wi-Fi (`intel/iwlwifi`, ath9k/10k/11k/12k, rtw88/89, rtlwifi, mediatek, brcm), Bluetooth (`intel/ibt-*`, `rtl_bt`, `qca`), Intel/AMD GPU ve `amd-ucode` alt kümesi; `regulatory.db` ayrı `wireless-regdb` paketinden. Tüm firmware değil, alt küme.
  * [ ] **NVIDIA Hibrit Desteği:** `nvidia-open` / tescilli sürücü entegrasyonu, `nvidia-drm.modeset=1` ve Wayland ortam değişkenleri.
  * [ ] **Çekirdek Gömülü Modülleri (`=y`):** `CONFIG_OVERLAY_FS`, `CONFIG_SQUASHFS`, `CONFIG_ISO9660_FS`, `CONFIG_LOOP`, `CONFIG_CGROUPS`, `CONFIG_DEVTMPFS`, `CONFIG_NF_TABLES`, `CONFIG_NFT_QUEUE`, `CONFIG_NETFILTER_NETLINK_QUEUE`, `CONFIG_ZRAM`, `CONFIG_DM_CRYPT`, `CONFIG_DRM_SIMPLEDRM` + modül kurulumu (`modules_install`).
* [ ] **Ses, Ağ ve DPI Aşım Servisleri:**
  * [ ] `NetworkManager` + `iwd` + `NetworkManager-wireguard` / `openvpn`. **`iwd` 3.12 ve `ell` 0.83 kuruldu ve VM testinde doğrulandı** (sanal Wi-Fi ile aygıt listesi, BIOS ve UEFI; çekirdeğe kablosuz yığın, `iwd` kripto/anahtar halkası seçenekleri ve Intel/Atheros/Realtek/MediaTek/Broadcom sürücü modülleri eklendi). **`NetworkManager` 1.50.0 kuruldu ve VM testinde doğrulandı:** `crypto=null` (802.1X sertifika işleme yok; kablosuz 802.1X `iwd` ile), `polkit=true` (6 Aralık 2026'da polkit kurulunca yeniden derlendi), Wi-Fi arka ucu `iwd`; bağımlılıklar `libndp`, `curl`, `libxml2`/`libxslt` (`xsltproc` koşulsuz gerekli). **Açık:** GnuTLS ile 802.1X, `NetworkManager-wireguard`/`openvpn`, `systemd-networkd` ile arayüz yönetimi ayrımı ve `linux-firmware` (gerçek Wi-Fi donanımı için).
  * [ ] `Zapret2` (`nfqws2` + `nftables` + `libnetfilter_queue` + `luajit`) ve 16 ISP/alternatif profili (`zapret2.service`, `nox zapret2`).
  * [ ] `PipeWire` + `WirePlumber` (Oturum yöneticisi) + `pavucontrol`.
* [ ] **Güvenlik, Şifreleme ve Secure Boot:**
  * [x] `cryptsetup` + `lvm2` (LUKS2 O-01 desteği). **`cryptsetup` 2.7.5 (OpenSSL arka ucu) ve `lvm2` 2.03.32 kuruldu; araçlar VM testinde çalışıyor (6 Aralık 2026).** `luksFormat`/açma işlevsel testi, initramfs kilit açma ve Calamares akışı açık.
  * [ ] `shim` + `efibootmgr` + imzalı GRUB/Linux kernel/modül hattı (UEFI Secure Boot açık). **`efibootmgr` 18 ve `shim` 16.1 (imzasız) derlendi, VM testinde `efibootmgr` ve `shimx64.efi` varlığı doğrulandı (6 Aralık 2026);** imzalama, MOK ve OVMF Secure Boot testi açık.

* [ ] **Sistem kimliği ve ağ sözleşmesi:** Hostname, hosts, fstab üretimi, DNS/resolv.conf ilişkisi, kullanıcı/grup politikası ve servis etkinleştirme hedef-kök manifestinde tanımlansın.
* [ ] **Erken boot ve donanım doğrulaması:** Initramfs içeriği, erken mikrokod sırası, root filesystem sürücüleri, GPU'ya özel ayarlar ve kernel/modül/initramfs güncellemesi birlikte test edilsin.
* [ ] **Plymouth:** P2-01 kapsamında tema kurulumu, font/görsel lisansları, boot ilerlemesi ve metin fallback'i eklensin.

**Geçiş koşulu:** Temel sistem VM'de init ve konsola açılır. DNS, ağ, saat, zram ve seçilen servisler sağlık kontrollerini geçer; seçilen donanımda ses, güç ve suspend/resume sonuçları kaydedilir. Firmware veya modül dosyasının varlığı tek başına test sonucu değildir.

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
* [ ] **Evrensel Paket Katmanı (`.deb`, AUR, AppImage via `nox`):**
  * [ ] `.deb` -> `.rpm` köprüsü (`nox deb2rpm` / `nox install ./dosya.deb` -> `ar`/`tar`/`rpmbuild` + `dnf5`).
  * [ ] `podman` (`crun`, `conmon`, `slirp4netns`, `fuse-overlayfs`, `fuse3`) + `distrobox` konteyner katmanı: AUR (`noxos-arch`, `yay`/`paru`) ve Debian `.deb --sandbox` (`noxos-debian`).
  * [ ] Kullanıcı dizininde `.AppImage` yönetimi (`nox install ./dosya.AppImage`, `.desktop` entegrasyonu).

* [ ] **RPM bootstrap ve sahiplik geçişi:** RPM makroları/spec tarifleri (`macros.noxos`, `generate_base_specs.py`), build bağımlılıkları, staging/DESTDIR çıktıları ve temel sistem dosyalarının RPMDB'ye kaydı ayrı aşama olsun. Kullanıcı arayüzü `nox` (`packaging/nox/nox.py`) tüm işlemleri `dnf5` üzerinden yürütür.
* [ ] **Depo üretimi ve güven politikası:** `createrepo_c`, yerel/çevrimdışı RPM deposu (`packaging/rpm/repo_manager.py`), paket imzası, repomd metadata imzası, `repo_gpgcheck`/yerel paket politikası, gerçek `RPM-GPG-KEY-noxos` dağıtımı ve anahtar değişimi tanımlansın. Yapılandırmada referans verilen anahtar ve depo erişimi doğrulanmadan güvenli güncelleme tamamlandı sayılmasın.
* [ ] **İşlem testleri:** Bağımlılık çözümü, dosya/config korunması, hatalı metadata/imza, yarıda kesilen işlem, `nox install`/`remove`/`update` hedef-kök davranışı ve host önbelleklerinin değişmezliği test edilsin.
* [ ] **Flathub kapsamı:** Sistem/kullanıcı deposu, tekrar çalıştırma, offline hata akışı ve GPU/32-bit runtime gereksinimleri doğrulansın.

**Geçiş koşulu:** Temiz hedefte `nox` (`dnf5`) ile paket kurma, kaldırma, güncelleme ve sorgulama çalışır; yanlış imza/anahtar reddedilir ve hedef dışına yazma yapılmaz.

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
  * [ ] **Klasik Uygulamalar:** `Thunar`, `Yazi`, `Neovim`, `Grim` + `Slurp` + `Swappy`, `MPV`, `Hyprlock`, varsayılan tarayıcı olarak `Helium` (Firefox'un yerine; manifest ve `mimeapps.list` güncel, derleme tarifi açık).
  * [ ] `xdg-desktop-portal` + `xdg-desktop-portal-hyprland`.
* [ ] **Grafik Uygulama Mağazası:**
  * [ ] **KDE Discover (`plasma-discover`):** Kirigami Qt6 tabanlı, Material 3 kart stili, Flathub + DNF5 birleşik desteği.
* [ ] **İkincil Ortam — KDE Plasma 6:**
  * [ ] `KDE Frameworks 6 (KF6)` + `Plasma Desktop` (KWin, Dolphin, Kate, Konsole).
  * [ ] `xdg-desktop-portal-kde`.
* [ ] **Giriş Yöneticisi (Display Manager):**
  * [ ] `SDDM` (Wayland modunda, Caelestia / Material You temalı).

* [ ] **Profil ve kullanıcı dağıtımı:** Paket profilleri, Wayland session dosyaları, SDDM/live autologin, `/etc/skel`, portal seçimi, polkit agent ve servis etkinleştirme tanımlansın. Live autologin ayarları kurulu sisteme taşınmasın.
* [ ] **Caelestia sözleşmesi:** Sabitlenen kaynak sürümündeki QML yolları/CLI çağrıları ile Hyprland sözdizimi doğrulansın; eksik launcher/pano/güç menüsü bağımlılıkları tariflere eklensin.
* [ ] **Tema ve terminal kabulü:** Varsayılan duvar kağıdı, Matugen şablonları, tema kalıcılığı, Kitty'nin kullanıcı kabuk başlangıcı, Starship palette'i, fontlar ve NoxOS Fastfetch logosu yeni kullanıcıda test edilsin.
* [ ] **Discover backend'i:** Flatpak ve DNF/RPM ile uyumlu PackageKit arka ucu, yetkilendirme ve gerçek işlem sonuçları doğrulansın.
* [ ] **Kısayol envanteri:** Çakışmalar giderilsin; Welcome rehberi ve iki masaüstü profilinin gerçek davranışı eşleşsin.

**Geçiş koşulu:** İnternet olmadan iki profil de açılır; panel, launcher, pano, ses/parlaklık, güç menüsü, portal, yetkilendirme ve Discover işlemleri test edilir. Eksik executable/QML yolu veya yalnız renk dosyası şablonu varsa özellik tamamlandı işaretlenmez.

## Faz 8: Kurulum Sihirbazı (Installer) ve Canlı İmaj (Live ISO)

Minimal rootfs/ISO doğrulaması masaüstü paketlerinin tamamlanmasını beklememeli: Faz 5 sonrasında konsol imajı ile bu fazın üretim yolu erken sınanır; masaüstü ve kurucu kabulü daha sonra eklenir.

* [ ] **Canlı Sistem (Live Initramfs) Mimarisi:**
  * [ ] CPU mikrokod entegrasyonu (erken önyükleme katmanı).
  * [ ] USB/CD cihazını etiketle (`LABEL=NOXOS_LIVE`) bulma.
  * [ ] `filesystem.squashfs` dosyasının `loop` üzerinden bağlanması.
  * [ ] RAM üzerinde `tmpfs` + `overlayfs` montajı.
  * [ ] `switch_root` ile canlı ortama geçiş ve SDDM üzerinden `noxos` kullanıcısının Hyprland canlı oturumuna otomatik girişi.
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
  * [ ] Masaüstü Seçimi: Caelestia Edition (Varsayılan) vs Plasma Edition + Zapret2 16 profil seçimi (`shellprocess@zapret2`).
  * [ ] DNF5 ve Flatpak hazır paket/profil önbelleğinin kopyalanması.
  * [ ] Kullanıcı oluşturma, K-10 root/sudo politikası, dil/klavye/saat dilimi ve GRUB kurulumu.
  * [ ] Türkçe/erişilebilirlik ve günlük gizliliği K-02, K-06, K-08 kapsamında; başarı/yeniden başlatma K-09 kapsamında doğrulansın.
* [ ] **NoxOS Welcome Uygulaması (`installer/noxos-welcome.py`):**
  * [ ] İlk açılışta güncelleme kontrolü, tek tıkla Flathub yazılım kurulumu ve kısayol rehberi.
* [ ] **Önyüklenebilir ISO Üretimi:**
  * [ ] `mksquashfs` ile kök sistemin sıkıştırılması (`zstd` algoritması ile).
  * [ ] GRUB EFI (`bootx64.efi` + `efiboot.img`) ve BIOS MBR hibrit önyükleme yapılandırması.
  * [ ] `xorriso` ile `NoxOS-1.0-x86_64.iso` imajının paketlenmesi.
* [ ] **CI/CD Pipeline (`.github/workflows/build-iso.yml`, ağır derleme için `build-system.yml`):**
  * [ ] `build-system.yml` (elle başlatılır) toolchain, LFS temel sistemi, Faz 5 paketleri, kernel, QEMU servis testi, initramfs/squashfs ve ISO paketlemeyi aşamalı işlerle çalıştırır. 3 Aralık 2026'da PR #1 ile `master`'a girdi; ilk koşu build kullanıcısı UID çakışmasıyla düştü (düzeltme PR #2), ikinci koşu sürüyor. Henüz uçtan uca başarılı koşu yok.
  * [ ] GitHub Actions üzerinde otomatik doğrulama, derleme ve ISO üretimi.
  * [ ] Her shell dosyası ayrı syntax/lint kontrolünden geçsin; `bash -n scripts/*.sh` tüm dosyaları ayrı ayrı doğrulamaz. Live-init ve kullanıcı configleri de kapsansın.
  * [ ] Paket API/host izolasyonu testleri, kernel/rootfs/initramfs/ISO build çıktıları ve VM boot testleri ayrı işler ve bağımlılıklar olarak tanımlansın.
  * [ ] Başarıda ISO, checksum, kaynak/paket manifesti ve test günlükleri artifact olarak saklansın; başarısızlıkta yayın yapılmasın.
* [ ] **Kurucu işlem motoru:** Preflight/dry-run, canlı medya ve bağlı diskleri dışlama, kapasite/aygıt kimliği kontrolü, gerçek bölümleme/kopyalama, fstab/saat dilimi, kullanıcı/parola işlemleri, profil/depo kurulumu ve bootloader doğrulaması eklensin.
* [ ] **Hata ve iptal güvenliği:** Onay veya preflight geçmeden diske yazılmasın; parolalar gizli/tekrarlı alınsın ve `.strip()` ile değiştirilmesin. Yarım kalan işte açık hata sonucu, kontrollü unmount ve yeniden deneme sağlansın. Güvenli iptal noktaları, geri alınamayan yazmalar ve güç kesintisinden kurtarma K-14 kapsamında tanımlansın.
* [ ] **Live oturum ayrımı:** `noxos` hesabı, offline paket/profil önbelleği, SDDM session/autologin ve canlı root mount devri oluşturulsun; kurulu sistem canlıya özel erişim ayarlarını miras almasın. K-13 imaj sonlandırmasıyla geçici/live veriler temizlensin ve kurulu sistem kimlikleri benzersiz oluşturulsun.
* [ ] **Welcome ilk açılışı:** Profil duyarlı autostart/kayıt ve tekrar gösterme tercihi; offline, yetki, iptal, başarısız komut ve eksik araç durumları test edilsin.

**Geçiş koşulu:** Live ISO QEMU/OVMF ve SeaBIOS altında açılır. Kurucu yalnız ayrı sanal disklerde doğrulanır; kurulan disk USB/ISO olmadan seçilen boot modunda açılır. Dual-boot'ta mevcut sistem ve NoxOS açılır; EFI/boot girdileri korunur. Türkçe, erişilebilirlik, disk ön kontrolü ve başarı/yeniden başlatma akışları geçer. Simülasyon mesajları veya dosyanın bulunması kurulum başarı kanıtı sayılmaz.

## Faz 9: Doğrulama Matrisi ve Yayın Bakımı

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

## Çalışma günlüğü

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
