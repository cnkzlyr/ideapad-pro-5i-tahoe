# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H) — macOS Test Raporu

Tarih: 2026-12-02 · macOS 26.7.3 (25G342) · SMBIOS MacBookPro16,2 · OpenCore DBG-108 (2026-09-27)
Yöntem: Yalnızca okuma testleri. Sistemde hiçbir ayar, kext veya EFI dosyası değiştirilmedi.
(USB bellek bir kez salt-okunur bağlandı, sonra çıkarıldı.)

## Özet tablo

| Bileşen | Durum | Kanıt |
|---|---|---|
| CPU / güç yönetimi | ✅ Çalışıyor | 16 çekirdek, X86PlatformPlugin, plugin-type=1, XCPM açık |
| RAM | ✅ | 32 GB |
| NVMe (UMIS 1 TB) | ✅ | PCIe x4 16 GT/s, TRIM açık |
| Wi-Fi (AirportItlwm) | ✅ | 802.11ac, 867 Mbps, ping sorunsuz |
| Bluetooth | ✅ | Açık, Intel USB 8087:0036 |
| Klavye (PS2) / Touchpad (I2C) | ✅ | VoodooPS2 + VoodooI2CHID bağlı |
| Kamera | ✅ | UVC 04f2:b829 algılandı |
| USB | ✅ | USBToolBox; alıcı, kamera ve USB bellek görünüyor |
| Pil | ✅ | %52, 14 döngü, sağlık ~%100 |
| **GPU (Xe-LPG+ 0x7d51)** | ⚠️ **Yalnızca görüntü var, hızlandırma yok** | Metal aygıtı: **0**, WindowServer **%147 CPU** |
| **Ses** | ❌ Çalışmıyor | Ses aygıtı yok |
| Parlaklık (OLED) | ❌ Görünmüyor | macOS'ta backlight/brightness düğümü yok |
| Uyku | ⏸ Kapalı (sleep 0, hibernatemode 0) | Hiç uyku denemesi kaydı yok |
| Thunderbolt/USB4 | ❌ | "No drivers are loaded" |
| Kararlılık | ⚠️ | 3 WindowServer watchdog çökmesi, 8 kapanma takılması (shutdown stall) |

## 1. GPU — "kuruldu ama eksik" hissinin nedeni

**Durum:** Ekran doğal çözünürlükte (2880×1800, HiDPI) çalışıyor. Ama **Metal/QE-CI yok**. Swift ile yapılan Metal testinde
`MTLCopyAllDevices()` → **0 aygıt** döndü. Arayüzün tamamı CPU'da yazılımsal olarak çiziliyor. Bu yüzden:
- WindowServer sürekli %100–150 CPU kullanıyor, bu da pili tüketiyor ve ısı yapıyor,
- `WindowServer … userspace_watchdog_timeout` çökmeleri oluşuyor
  ("WindowServer main thread … 40 seconds since last successful checkin"),
- animasyonlar, video ve tarayıcı kasıyor.

**Bulunan yapı:**
- Yüklü: `XeGfxIntelFB 0.9.7` ve `XeGfxAGDC 0.1.1` (watchthelight).
- Aynı anda `UEFIGraphicsFB` + `IONDRVFramebuffer` da ekrana bağlı. **İki framebuffer** var: `display` ve `.Display_boot`.
- `/Library/Extensions/XeGfxAccel.kext` (IOClass `NMXAccel`) ve `XeGfx.kext` diskte duruyor ama **YÜKLÜ DEĞİL**.
- Sistemde sahte bir `IOAccelerator` uyumluluk kaydı var. Bu kayıt `MetalPluginName = AGXMetalA12` (Apple Silicon'a ait bir eklenti)
  ve sahte AMD 0x1002/0x6810 aygıtı gösteriyor. Bu kayıt x86 üzerinde gerçek Metal sağlayamaz. Yalnızca uygulamaları "GPU var" diye kandırır.
- USB'deki `startup.nsh`, `config.plist.oncesi-xegfx` ve `config.plist.oncesi-hizlandirma` yedeklerini geri yüklüyor.
  Bu da hızlandırma denemesinin daha önce açılışı bozduğunu gösteriyor.

**Gerçekçi değerlendirme:** Apple, Ice Lake'ten (Gen11) sonra hiçbir Intel iGPU için sürücü yazmadı. Arrow Lake'in GPU'su Xe-LPG+ (Meteor Lake türevi).
Bilinen tek açık proje olan WhateverXe Tiger/Alder/Raptor Lake'i hedefliyor. Arrow Lake'i desteklemiyor.
Arrow Lake için **çalışan, doğrulanabilir bir Metal sürücüsü bulamadım**. XeGfxAccel'in kaynağını da doğrulayamadım.
Tam hızlandırma bugün için gerçekçi değil. Yapılabilecek olan, yazılımsal çizimin yükünü azaltmak.

## 2. Ses — neden yok

`HDEF@1F,3` (8086:7728, Lenovo 17aa:3843) **class-code 0x040100** bildiriyor. Bu, klasik HDA (0x040300) değil,
**Intel SST/SOF DSP modu** (dijital mikrofonlu dizüstülerde yaygın). AppleHDA bu modda codec'e ulaşamıyor.
`AppleALC` ve `SimpleHDA` ikisi birden yüklü, ikisi de `!registered` (bağlanamamış). (`layout-id=7` / `alc-layout-id=21` normal: AppleALC config'teki 21 değerini bu şekilde taşır. Sorun değil.)

## 3. Diğer bulgular
- **Parlaklık:** Panel ATNA40HQ01 (OLED). OLED parlaklığı DPCD/AUX üzerinden yönetilir. `XeGfxBacklight` yüklü ama macOS'a parlaklık değeri bildirmiyor.
- **Uyku:** Kapalı tutulmuş. Hızlandırılmış GPU sürücüsü olmadan uyanmanın siyah ekranla bitme ihtimali yüksek. Şimdilik kapalı kalması doğru.
- **Kapanma takılmaları:** Son 2 günde 8 kayıt var. Raporlar ikili (binary) formatta. Çözmek için `sudo spindump -i` gerekiyor.
- **Açılış:** OpenCore **dahili disk EFI'sinde (disk0s1)**, Windows ile ortak. USB bellekte OC yok, sadece kurtarma kabuğu var.
  USB'de ayrıca iki Lenovo `.exe` (BIOS/firmware güncellemesi olabilir) duruyor. **BIOS güncellemesi bu kurulumu bozabilir.**
- **Güvenlik:** SIP büyük ölçüde kapalı, `amfi=0x80` ile AMFI kapalı, kaynağı doğrulanmamış kextler yüklü.
  Önemli hesaplar ve Anahtar Zinciri için bunu bilerek kullanın.
- **boot-args:** `-igfxvesa` WhateverGreen parametresi. WEG yüklü olmadığı için etkisiz. `xegfx.nvram_trace=0` zararsız.

## 4. Çözüm önerileri (güvenliden riskliye)

### A — Sıfır risk, hemen yapılabilir (Sistem Ayarları, geri alınabilir)
1. **Erişilebilirlik → Ekran → "Saydamlığı azalt" ve "Hareketi azalt"** açın. Yazılımsal çizimde en büyük kazancı bunlar sağlar.
2. **Ekranlar → çözünürlük:** "Daha fazla alan" seçeneklerinden uzak durun. HiDPI 1440×900 kalsın, ya da deneme olarak HiDPI dışı 1440×900 kullanın.
   Bu, çizilen piksel sayısını 4'te 1'e indirir.
3. Hareketli duvar kağıdı, ekran koruyucu ve widget'ları kapatın. Tarayıcıda donanım hızlandırmasını kapatın
   (zaten yazılımsal çalışıyor, bazı uygulamalar sahte IOAccelerator kaydı yüzünden yanlış yola girebilir).
4. Ses için: **USB ses kartı/USB kulaklık** ya da **Bluetooth kulaklık** kullanın. İkisi de sürücüsüz çalışır.

### B — Düşük risk (önce EFI yedeği, USB kurtarma hazır)
5. **EFI yedeği:** `disk0s1/EFI/OC` klasörünün tamamını USB'ye kopyalayın. Şu an USB'de OC kopyası yok.
6. **Tek framebuffer:** `UEFIGraphicsFB` *veya* `XeGfxIntelFB`'den birini config.plist'te `Enabled=false` yapıp karşılaştırın.
   İki sürücü arasındaki çekişme, WindowServer donmalarında rol oynuyor olabilir.
7. **Ses kextleri:** SOF modunda ikisi de işe yaramıyor. `SimpleHDA` ve `AppleALC`'nin ikisini birden açık tutmayın.
   İkisini kapatmak açılışı biraz hızlandırır, kayıp olmaz.
8. `-igfxvesa` parametresini temizleyin (estetik/düzen).

### C — Orta / yüksek risk — önermiyorum ya da çok dikkatli yapılmalı
9. `XeGfxAccel.kext`'i **yüklemeyin**. Kaynağı doğrulanmadı ve USB kurtarma betiği zaten bir hızlandırma denemesinin açılışı bozduğunu gösteriyor.
10. BIOS'ta ses modunu HDA'ya çevirmek (Lenovo'da genellikle bu seçenek yok, gizli menü gerektirir), uyku testi, Thunderbolt.

## 5. EFI / config.plist incelemesi (salt-okunur, `mount_msdos -o rdonly`)

**Genel:** Config düzgün (`plutil -lint` OK) ve bilinçli kurulmuş:
- DMAR ve MADT siliniyor, yerine özel `APIC.aml` ve tam `DSDT.aml` yükleniyor.
- CPUID Comet Lake (0xA0655) olarak taklit ediliyor.
- `ProvideCurrentCpuInfo` ve `AppleXcpmCfgLock` açık.
- WhateverGreen kapalı. UEFIGraphicsFB açık.
- iGPU'ya yalnızca `AAPL,boot-display`, `model` ve `name` ekleniyor.
- `ArrowLakeHI2C.kext` sadece bir Info.plist (VoodooI2C'yi 8086:7778/7750'ye bağlıyor). Touchpad'in çalışmasını bu sağlıyor.

**⚠️ En önemli bulgu — USB kurtarma planında boşluk var:**
- `config.plist`, `.oncesi-hizlandirma`, `.oncesi-xegfx` ve `.oncesi-touchpad` dosyalarının **dördü de birebir aynı** (aynı md5).
  USB'deki `startup.nsh` bunlardan birini geri yüklerse **hiçbir şey değişmez**.
- XeGfx kextleri OpenCore'da değil, **`/Library/Extensions` + `AuxiliaryKernelExtensions.kc`** (2 Aralık 01:22) içinde.
  Yani config yedeği bu kextleri devre dışı bırakamaz.
- Şu an Aux KC'de yalnızca `XeGfxIntelFB` ve `XeGfxAGDC` yüklü. `XeGfxAccel` yüklenmemiş, bu iyi.
  Ama bir güncelleme veya kext onayı sonrası yüklenir ve açılışı bozarsa **gerçek kurtarma yolları** şunlar:
  1. OpenCore menüsünde boot-args'a `-x` ekleyerek **Güvenli Mod**da açmak (3. parti /L/E kextleri yüklenmez),
  2. Recovery → Terminal → `rm -rf "/Volumes/Macintosh HD/Library/Extensions/XeGfx"*` ve ardından `kmutil` ile Aux KC'yi yeniden oluşturmak.

  Önerim: `XeGfxAccel.kext` ve `XeGfx.kext` (ikisi de kullanılmıyor) /L/E'den çıkarılsın.
  Böylece istemeden yüklenme ihtimali ortadan kalkar. (Silmek yerine masaüstüne taşınabilir.)

**Gerçek geçmiş yedekler** (farklı olanlar): `.bak` (ilk hali), `.oncesi-ufb`, `.oncesi-trim`, `.oncesi-siyah-ekran`.
Bunlar artık eski. Geri yüklenmeleri Wi-Fi BE200, ArrowLakeHI2C ve DMAR/MADT düzeltmelerini kaldırır, **kullanmayın**.

**Config'te yapılabilecek küçük ve güvenli değişiklikler** (önce mevcut config.plist'in tarihli bir kopyası):
| Değişiklik | Etki | Risk |
|---|---|---|
| `SimpleHDA.kext` → Enabled=false | Bağlanamayan ses kextini kaldırır | Çok düşük |
| boot-args'tan `-igfxvesa` sil | WEG kapalı, bu parametre etkisiz | Yok |
| `DSDT-norename.aml` | Diskte duruyor ama config'te yok. Temizlik için silinebilir | Yok |
| `UEFIGraphicsFB.kext` → Enabled=false | Tek framebuffer kalır (XeGfxIntelFB), WindowServer donmalarını azaltabilir | **Orta.** Siyah ekran olursa OC menüsünden eski config ile açılmak gerekir |

**Güvenlik notu:** `SecureBootModel=Disabled`, `Vault=Optional`, `ScanPolicy=0`, `DmgLoading=Any` ve `csr-active-config=0x0A03` kullanılıyor.
Hackintosh için olağan ayarlar, ama sistemi açık hale getiriyorlar. OpenCore **DEBUG** sürümü de açılışı biraz yavaşlatır. Kararlı hale gelince RELEASE sürümüne geçilebilir.

EFI şu an `~/efi-ro` klasörüne salt-okunur bağlı. İşiniz bitince `sudo umount ~/efi-ro` ile çıkarın.

Kaynaklar: [WhateverXe wiki](https://github.com/b00t0x/WhateverXe/wiki) ·
[Arrow Lake Xe-LPG+ (WCCFtech)](https://wccftech.com/intel-arrow-lake-cpus-feature-arc-xe-lpg-plus-gpu-xmx-hardware-xess-acceleration/) ·
[Linux Xe sürücüsü belgeleri](https://kernel.org/doc/html/v6.19/gpu/xe/index.html)
