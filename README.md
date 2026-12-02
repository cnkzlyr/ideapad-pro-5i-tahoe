# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H) — macOS 26 Tahoe Rehberi

Bu depo, **Lenovo IdeaPad Pro 5i (Intel Core Ultra 9 285H / Arrow Lake-H)** üzerinde **macOS 26 Tahoe** kurulumu sonrasında USB'siz açılış, varsayılan boot ayarı, performans optimizasyonu, donanım kontrolleri ve **Intel Arc (`8086:7D51`)** grafik hızlandırma (`WTLIntelGfx / XeGfx`) adımlarını içerir.

> [!NOTE]
> Güvenlik amacıyla kişisel `SMBIOS` seri numaraları, `config.plist` veya OEM `DSDT.aml` dosyaları bu depoya **konulmamıştır**. Aşağıdaki scriptler doğrudan bilgisayarındaki çalışan `/Volumes/OPENCORE/EFI` üzerinden çalışır.

---

## Donanım Özeti (Doğrulanan PCI Kimlikleri)

| Bileşen | Donanım / PCI ID | Durum |
| :--- | :--- | :--- |
| **İşlemci** | Intel Core Ultra 9 285H (Arrow Lake-H) | ✅ Çalışıyor (`SSDT-PLUG-ALT` + `APIC.aml` x2APIC + `ProvideCurrentCpuInfo`) |
| **iGPU** | Intel Arc Graphics (`8086:7D51`, Xe-LPG+) | 🟡 VESA (`UEFIGraphicsFB`) / ⚡ Metal için `WTLIntelGfx` (`XeGfx`) |
| **Wi-Fi 7** | Intel BE200 (`8086:272B`) | ✅ Çalışıyor (`Ersiter/Eric-AirportItlwm` FIX31 + `itlwm_he=1`) |
| **Bluetooth** | Intel BT 5.4 | 🟡 `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup` yüklü |
| **Ses** | Arrow Lake-H Audio (`8086:7728`, `layout-id=21`) | 🟡 `SimpleHDA` + `AppleALC` yüklü (kontrol edilecek) |
| **Batarya** | Lenovo EC | ✅ Çalışıyor (`SMCBatteryManager`) |
| **Touchpad / Klavye** | I2C HID + PS/2 (`8086:7778-777B`, `7750-7751`) | 🔧 [`scripts/6-touchpad-duzelt.sh`](scripts/6-touchpad-duzelt.sh) (`ArrowLakeHI2C.kext` + `-vi2c-force-polling`) |
| **NVMe SSD** | `1CC4:5414` | ✅ Çalışıyor (`SetApfsTrimTimeout=0`, `NVMeFix`) |

> 📖 **Tüm süreç, Claude'un USB EFI müdahaleleri (`APIC.aml`/`DSDT.aml`), `EXITBS:START` ve `Setup Assistant` siyah ekran çözümleri, `bcdedit` UEFI kaydı ve teknik referanslar için:** [`DOCS/GUNLUK-VE-TEKNIK-NOTLAR.md`](DOCS/GUNLUK-VE-TEKNIK-NOTLAR.md)

### Depodaki Scriptler
* [`scripts/0-hepsi-duzelt.sh`](scripts/0-hepsi-duzelt.sh) — Sessiz açılış (`-v` kapalı), `2880x1800` (`Max`) çözünürlük, S0ix uyku koruması ve UI animasyon hızlandırması
* [`scripts/1-ssd-efi-kur.sh`](scripts/1-ssd-efi-kur.sh) — USB'deki OpenCore'u `EFI/Microsoft`'a dokunmadan SSD EFI'ye kurar (`LauncherOption=Full`)
* [`scripts/2-donanim-kontrol.sh`](scripts/2-donanim-kontrol.sh) — Ses, Bluetooth, Wi-Fi, CPU, pil ve kext durumunu listeler
* [`scripts/3-performans-ayarlari.sh`](scripts/3-performans-ayarlari.sh) — `pmset sleep 0` ve VESA arayüz hafifletmeleri
* [`scripts/4-xegfx-hazirla.sh`](scripts/4-xegfx-hazirla.sh) — `WTLIntelGfx` ön kontrol ve kaynak klonlama
* [`scripts/5-grafik-kur.sh`](scripts/5-grafik-kur.sh) — `8086:7D51` için durum kontrollü ve kaldığı yerden devam eden tam `WTLIntelGfx / XeGfx` Metal grafik kurucusu
* [`scripts/6-touchpad-duzelt.sh`](scripts/6-touchpad-duzelt.sh) — Arrow Lake-H I2C kontrolcüleri (`8086:7778-777B`, `7750-7751`) için `ArrowLakeHI2C.kext` + `VoodooI2C` eşlemesi
* [`scripts/7-durum-tamir-rapor.sh`](scripts/7-durum-tamir-rapor.sh) — Mevcut durumu analiz edip Masaüstü'ne `tahoe-rapor-once.txt` yazar, eksikleri otomatik kurar/tamirler ve reboot etmeden `tahoe-rapor-sonra.txt` üretir
* [`scripts/coz-recovery.sh`](scripts/coz-recovery.sh) — Recovery Terminal üzerinden `Setup Assistant` siyah ekranını atlama scripti

---

## Hızlı Başlangıç (macOS Terminal'de Tek Komutla Çalıştır)

### Tek Script ile Tam Kontrol + Eksikleri Otomatik Tamamlama + Log (Reboot Etmez)
```sh
curl -fsSLO https://raw.githubusercontent.com/cnkzlyr/ideapad-pro-5i-tahoe/main/scripts/7-durum-tamir-rapor.sh && chmod +x 7-durum-tamir-rapor.sh && bash 7-durum-tamir-rapor.sh
```
Bu script Masaüstü'ne **`tahoe-rapor-once.txt`** ve **`tahoe-rapor-sonra.txt`** dosyalarını oluşturur.

### Manuel Kurulum / İndirme
```sh
mkdir -p ~/tahoe-setup && curl -sL https://github.com/cnkzlyr/ideapad-pro-5i-tahoe/archive/refs/heads/main.tar.gz | tar -xz --strip-components=1 -C ~/tahoe-setup && cd ~/tahoe-setup && chmod +x scripts/*.sh
```

### Tek Komutla Sessiz Açılış + Touchpad + GPU Tamamlama
```sh
mkdir -p ~/tahoe-setup && curl -sL https://github.com/cnkzlyr/ideapad-pro-5i-tahoe/archive/refs/heads/main.tar.gz | tar -xz --strip-components=1 -C ~/tahoe-setup && cd ~/tahoe-setup && chmod +x scripts/*.sh && bash scripts/0-hepsi-duzelt.sh && bash scripts/6-touchpad-duzelt.sh && bash scripts/5-grafik-kur.sh
```
Ardından yeniden başlatıp açılışta Metal GPU'yu devreye almak için:
```sh
sudo /usr/local/bin/xegfx-aktif-et.sh
```

---

## Adım 1: USB'siz SSD'den Açılış + Varsayılan macOS Boot

USB belleğin bilgisayara takılıyken (`/Volumes/OPENCORE` bağlıyken) çalıştır:

```sh
bash scripts/1-ssd-efi-kur.sh
```

Bu script:
1. Dahili NVMe SSD üzerindeki EFI bölümünü (`diskutil list internal physical`) bulur ve bağlar.
2. Windows'un **`EFI/Microsoft`** klasörüne **hiç dokunmaz**.
3. Orijinal `EFI/BOOT/BOOTx64.efi` dosyasını `BOOTx64.efi.winbak` olarak yedekler.
4. Çalışan `EFI/OC` ve `BOOTx64.efi`'yi SSD EFI'ye kopyalar.
5. SSD üzerindeki `config.plist` içinde gereksiz 256 KB debug loglarını ve `SysReport` dökümünü kapatır (`Target = 0`, `SysReport = false`), bekleme süresini `3` saniyeye çeker (`Timeout = 3`, `AllowSetDefault = true`).
6. USB'deki EFI'ye **dokunmaz** — USB kurtarma anahtarı olarak sağlam kalır.

### Varsayılan macOS Boot Nasıl Seçilir?
1. USB'yi çıkar ve laptopu yeniden başlat.
2. OpenCore menüsü doğrudan SSD'den açıldığında **`Macintosh HD`** üzerine gelip klavyeden **`Ctrl + Enter`** yap.
3. Bundan sonra her açılışta **3 saniye içinde otomatik macOS** başlar.
4. *(Eğer Lenovo BIOS otomatik Windows'u açarsa: `F2` ile BIOS → Boot Order içinden OpenCore/UEFI girdisini üste al.)*

> [!WARNING]
> **Windows & BitLocker Notu:** Windows'a girmek istediğinde OpenCore menüsü yerine laptop açılışında **`F12` → Windows Boot Manager** kullanman önerilir. OpenCore üzerinden Windows başlatıldığında BitLocker kurtarma anahtarı sorabilir.

### İsteğe Bağlı: Sessiz Açılış (Verbose `-v` Yazılarını Kapatmak)
Sistemin tamamen oturduğundan emin olduktan sonra SSD EFI üzerindeki `-v` yazısını kaldırıp doğrudan Apple logosuyla açmak istersen:
```sh
bash scripts/1-ssd-efi-kur.sh --quiet-boot
```

---

## Adım 2: Performans ve Uyku Ayarları + Donanım Kontrolü

### 2A. Donanımları Kontrol Et
```sh
bash scripts/2-donanim-kontrol.sh
```
Çıktıyı inceleyip (özellikle **Ses / Audio**, **Bluetooth**, **CPU** ve **Kext** durumunu) eksik kalan varsa düzenleyebiliriz.

### 2B. Performans ve S0ix Uyku Düzeltmesi
Lenovo IdeaPad Pro 5i BIOS'unda klasik S3 uyku modu yoktur (yalnızca Modern Standby S0ix vardır ve macOS bunu desteklemez; uyku denendiğinde cihaz kilitlenebilir). Ayrıca yazılım ekran (`UEFIGraphicsFB`) modunda şeffaflık kapalı kalmalıdır:

```sh
bash scripts/3-performans-ayarlari.sh
```

Bu script:
- `sleep 0`, `hibernatemode 0`, `standby 0`, `autopoweroff 0` uygulayarak boştayken kilitlenmeleri önler.
- `DisableSolarium`, `reduceTransparency` ve `reduceMotion` ayarlarını korur.

---

## Adım 3: Intel Arc (`8086:7D51`) Grafik Hızlandırma (`WTLIntelGfx / XeGfx`)

### Gerçek Durum ve Uyarılar
* Apple, Intel Core Ultra (Arrow Lake-H `8086:7D51`) dahili ekran kartı için resmi sürücü sağlamamaktadır.
* **`watchthelight-labs/WTLIntelGfx` (`XeGfx`)** projesi, Linux `i915` / FreeBSD `drm-kmod` + Mesa `ANV` Vulkan + Metal çevirmen katmanıyla `8086:7D51` (macOS Tahoe 26.6 dahil) üzerinde Metal ve Vulkan hızlandırma çalıştırabilmektedir.
* **Önemli:**
  1. `WTLIntelGfx` geliştirici sürücüsüdür; tüm masaüstü deneyimi için gereken `XeGfxAccel.kext`, `XeGfxAGDC.kext`, `NVMTLDriver.bundle` ve `Mesa ANV` doğrudan bu Mac üzerinde derlenir (`XeGfx.kext` ve `XeGfxIntelFB.kext` hazır release olarak indirilebilir).
  2. Hızlandırma için `boot-args` içine **`amfi=0x80 ipc_control_port_options=0`** eklenmesi ve SIP'in kapalı (`0xA43` — şu an sende zaten açık değil, `0xA43` ayarlı!) olması gerekir.
  3. Kurulumda `/Library/Extensions` ve `AuxiliaryKernelExtensions.kc` (`kmutil`) güncellenir; bu yüzden **Adım 1 (USB'siz SSD boot + sağlam USB kurtarma diski)** bitmeden bu adıma geçilmemelidir.

### Ön Hazırlık Scripti
Grafik derleme ortamını kontrol etmek ve kaynakları hazırlamak için:
```sh
bash scripts/4-xegfx-hazirla.sh
```

### Tek Script ile Grafik Hızlandırma (Durum Kontrolü + Eksik Ne Varsa Kurulum)
`İndirilenler` klasörüne indirip doğrudan çalıştırabileceğin otomatik script:
```sh
chmod +x ~/Downloads/5-grafik-kur.sh
bash ~/Downloads/5-grafik-kur.sh
```
Bu script önce sistemde nelerin kurulu olduğunu kontrol eder (`Xcode CLT`, `MacPorts`, `LLVM 20`, `Rust`, `Mesa ANV`, `XeGfx`), eksik olanları sırayla kurar (`XeGfxIntelFB.kext`'i `0x7d518086` için otomatik yamalar), ardından kurulum bittiğinde yeniden başlatıp `sudo /usr/local/bin/xegfx-aktif-et.sh` ile Metal hızlandırma + şeffaflığı açmanı sağlar.

Detaylı derleme ve kurulum sırası (üst kaynak: [watchthelight-labs/WTLIntelGfx](https://github.com/watchthelight-labs/WTLIntelGfx)):
1. `xcode-select --install` (Xcode Command Line Tools)
2. `build/build_xegfx.sh`, `build/build_xegfxaccel.sh`, `build/build_xegfxintelfb.sh`, `build/build_xegfxagdc.sh`, `build/build_plugin.sh`, `build/build_xlate.sh`
3. `userland/scripts/build_libdrm.sh`, `build_host_clc.sh`, `build_mesa.sh`
4. `sudo tools/install.sh` (geri almak için: `sudo XEGFX_MODE=uninstall tools/install.sh`)
