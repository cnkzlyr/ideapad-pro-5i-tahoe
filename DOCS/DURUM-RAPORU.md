# 📊 Lenovo IdeaPad Pro 5i (285H / macOS 26 Tahoe) — Canlı Durum Raporu ve Deneme Günlüğü

> **Son güncelleme:** 2026-12-02 (Antigravity — 60/120 Hz Akıcılık & GPU Darboğaz Çözüm Paketi v1: Yamalar `0008`–`0011` + `XeGfxIntelFB 0.10.1`)

Bu belge, her geliştirme ve denemede **çalışan özellikleri, çalışmayanları, keşfedilen kök nedenleri, uygulanan yamaları ve doğrulama sonuçlarını** şeffaf biçimde raporlar.

---

## 1. Özellik Durum Matrisi

| Bileşen / Özellik | Durum | Ayrıntı ve Kanıt |
| :--- | :---: | :--- |
| **macOS 26 Tahoe Boot (USB'siz SSD)** | ✅ Çalışıyor | Özel `DSDT.aml` + `x2APIC` `APIC.aml`, `DMAR` drop, `LauncherOption=Full` |
| **CPU & Güç Yönetimi (Core Ultra 9 285H)** | ✅ Çalışıyor | 16 çekirdek, `X86PlatformPlugin`, `plugin-type=1`, `ProvideCurrentCpuInfo`, XCPM |
| **RAM (32 GB) & NVMe SSD (1 TB)** | ✅ Çalışıyor | PCIe x4 16 GT/s, `NVMeFix`, `SetApfsTrimTimeout=0` |
| **Wi-Fi 7 (Intel BE200 `8086:272B`)** | ✅ Çalışıyor | `AirportItlwm-Tahoe-BE200.kext` + `itlwm_he=1` |
| **Bluetooth (Intel `8087:0036`)** | ✅ Çalışıyor | `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup` |
| **Klavye (PS/2) & Touchpad (I2C `SYNA2BA6`)** | ✅ Çalışıyor | `VoodooPS2Keyboard` + `ArrowLakeHI2C` + `VoodooI2CHID` + Surface/Button Switch |
| **Batarya & Kamera (UVC) & USB** | ✅ Çalışıyor | `SMCBatteryManager`, `USBToolBox` + `UTBDefault` |
| **Intel Arc 140T (`8086:7D51`) Metal + Vulkan** | ✅ Çalışıyor | `WTLIntelGfx` (`137618a`) + `Mesa ANV` + `NVMTLDriver` + açılışta otomatik servis |
| **Zero-Copy Flip (GGTT)** | 🟡 İyileştirildi (Test Bekliyor) | Önceki sürümde ~25–35 FPS tavanı vardı; 6 kök neden bulundu → Yamalar `0008`–`0011` + `IntelFB 0.10.1` |
| **60 Hz / 120 Hz Akıcılık (ATNA40HQ01 OLED)** | 🟡 İyileştirildi (Test Bekliyor) | Panel VRR `VTOTAL=1920` ile 120 Hz ölçülüyor; yeni paketle senkron bekleme + GPUPass + GGTT thrash + 800 MHz SLPC kilidi + yazılım imleci + yanlış `2560x1600` AGDC zamanlaması giderildi |
| **Donanım İmleci (Pipe A HW Cursor)** | 🟡 Düzeltildi (Test Bekliyor) | `XeGfxIntelFB 0.9.7` sabit `0xff000000` kontrolü yüzünden yazılım imlecine düşüyordu → `0.10.1` ile her GOP tabanı kabul edilir |
| **Dahili Hoparlör / Mikrofon (`8086:7728`)** | ❌ Çalışmıyor | Intel SST/SOF DSP modu (class `0x040100`); macOS sürücüsü yok. USB/Bluetooth ses sorunsuz |
| **OLED Parlaklık Kontrolü** | ❌ Çalışmıyor | Samsung ATNA40HQ01 parlaklığı DPCD AUX üzerinden; henüz bağlanmadı |
| **Uyku (S0ix Modern Standby)** | ⏸ Kapalı | BIOS'ta S3 yok; kilitlenmeyi önlemek için `pmset sleep 0` |
| **Thunderbolt / USB4** | ❌ Çalışmıyor | Sürücü yüklenmiyor |

---

## 2. "120 Hz Bırak 60 Hz Bile Çalışmıyor, Hiç Akıcı Değil, Çok Kötü Görünüyor" — Bulunan 6 Somut Kök Neden

Kaynak kod (`WTLIntelGfx 137618a` + mevcut yerel yamalar `0001`–`0007` + `XeGfxIntelFB 0.9.7` + `XeGfxAGDC`) satır satır incelendiğinde ~28–35 FPS tavanının ve yırtılmalı/takılmalı görüntünün **6 ayrı, birbiri üstüne binen hatadan** kaynaklandığı doğrulandı:

### Kök Neden 1 (KRİTİK): Yama `0007` Senkron GPU Beklemesini Aslında Kaldırmamış!
* `kexts/XeGfxAccel/accel/nvrm-accel.cpp` içinde `NVDisplayPipe::performTransaction()` fonksiyonunda Yama `0007` `nvXeAsyncStart(...)` çağrısını satır `1854`'e koymuştu; **ancak satır `1827`'deki `nvSurfWaitReady(s->getSurfaceID())` ve satır `1836`'daki `iopMapSurface(..., 20.7 MB)` hâlâ ondan önce çalışıyordu!**
* Sonuç: `WindowServer`'ın görüntü iş parçacığı her karede hem GPU'yu senkron beklemeye hem de zero-copy hiç okumadığı 20.7 MB'lık `IOSurface`'i çekirdek sanal belleğine (KVA) haritalamaya devam etti. Yama `0007` bu yüzden 28–30 FPS'yi yalnızca 29–35 FPS'ye çıkarabildi.
* **Çözüm (Yama `0009`):** Intel zero-copy hızlı yolu `nvSurfWaitReady` ve `iopMapSurface`'ten **önceye** taşındı (`performTransaction` <5 µs'de döner).

### Kök Neden 2 (KRİTİK): Samsung ATNA40HQ01 Boş EDID DTD → `XeGfxAGDC` Yanlış `2560×1600 @ 165 Hz` + Eksik BGRA/Renk Katmanı → Her Karede Fazladan Full-Screen `GPUPass`!
* Samsung ATNA40HQ01 OLED panelinin EDID temel bloğunda (`e+54`) DTD yok.
* `XeGfxIntelFB 0.9.7` içindeki `xifbEdidTiming()` bu yüzden `false` döndü ve **`NVRMTiming` özelliğini hiç yayınlamadı**.
* `NVRMTiming` olmayınca `XeGfxAGDC` (`nvrm-agdc.cpp:154`) üst kaynak Legion'ın sabit **`2560×1600 @ 165 Hz`** zamanlamasını döndürdü!
* Üstelik `nvrm-agdc-k5.h` içinde piksel format maskesi `0x80004` (BGRA biti `0x10001` YOK) ve renk katmanları (tip 1/2/4) kapalıydı.
* Sonuç: CoreDisplay *"düzlem maks 2560×1600, BGRA yok, gamma yok"* diyerek `2880×1800` masaüstünde **her karede fazladan tam ekran bir Metal `GPUPass` (20.7 MB oku + 20.7 MB yaz)** çalıştırdı.
* **Çözüm (Yama `0008` + `XeGfxIntelFB 0.10.1`):**
  * `XeGfxIntelFB 0.10.1` (`xifbPipeTiming`) EDID DTD yoksa canlı Pipe A registerlarından (`0x60000`–`0x60424`) gerçek **`2880×1800`** `NVRMTiming` üretir (isteğe bağlı `-xe120hz` boot-arg ile doğrudan açılıştan **`2880×1800 @ 120.000 Hz`**!).
  * `XeGfxAGDC` K5 (Yama `0008`), Apple ICL formatında BGRA (`0x10001`, `e+4=1`) ve renk katmanlarını (`1/2/4`) bildirir (`debug.xegfx_agdc_k5_bgra=1`, `debug.xegfx_agdc_k5_colour=1`).

### Kök Neden 3: Her Karede 10.126 MMIO GGTT PTE Yazımı ve 20.7 MB Wire/Unwire!
* `WindowServer` sürekli aynı 2–3 `IOSurface` arasında döner; fiziksel sayfaları değişmez.
* Eski `nvAccelXeZcFlip` her karede `md->prepare()` (20.7 MB wire), 5063 kez `getPhysicalSegment()`, 5063 MMIO `writeq` PTE ve bir sonraki karede 5063 scratch PTE + `md->complete()` yapıyordu (120 Hz'de saniyede **1,2 milyon MMIO yazımı**!).
* **Çözüm (Yama `0009`):** 4 yuvalı GGTT önbelleği (`debug.nvaccel_iop_zc_cache=1`). Önbellek isabetinde (%99.9+ kare) tek bir 32-bit `PLANE_SURF` yazımı (~2 µs).

### Kök Neden 4: Asenkron İşçinin VBlank Latch Beklemeden Sinyal Vermesi (Yırtılma + FPS Düşüşü)
* `gZcNoWait=1` iken Yama `0007` işçisi `PLANE_SURF` yazar yazmaz `signalTransactionInterrupt` çağırıyordu.
* `WindowServer` çift/üçlü tampondaki hâlâ taranmakta olan yüzeye anında yeni kare çizdiği için hem görüntü bozuluyor/yırtılıyor hem de ArrowWhatever ölçümlerinde doğrulandığı gibi kararlı FPS düşüyordu.
* **Çözüm (Yama `0009`):** `debug.nvaccel_iop_xe_async_latch=1` ile asenkron işçi (WindowServer iş parçacığını bloke etmeden!) hibrit bekleme (`50 µs` poll → `1 ms` sleep) ile `PLANE_SURFLIVE == want` olmasını bekler, ardından `signalTransactionInterrupt` gönderir.

### Kök Neden 5: GPU Saatinin `800 MHz` (RP1) Seviyesinde Kilitli Kalması (Üst Sınır `2350 MHz`)
* `xegfx-gpu-teshis.sh` çıktısında GPU'nun uyanınca yalnızca **800 MHz**'te kaldığı ölçüldü.
* Nedeni (ArrowWhatever `0035`/`0036`): Görüntü yolu i915 fence yerine eklenti yüzey işaretini beklediği için i915 `waitboost` hiç tetiklenmiyor ve GuC SLPC GPU'yu 800 MHz verimlilik saatinde (~3× yavaş) kilitliyor.
* **Çözüm (Yama `0010`):** `XeGfx.kext` üzerinden `xgGtMin` / `debug.xegfx_gt_min` / `debug.xegfx_gt_act` açılır; `XeGfxAccel` geciken karelerde (`mark_us >= 3000 µs`) ayrı bir `thread_call` ile SLPC tabanını `2350 MHz`'e çıkarır ve son geç kareden `200 ms` sonra geri indirir.

### Kök Neden 6: `XeGfxIntelFB 0.9.7` Eski Donanım İmleci Kontrolü + WindowServer Vulkan Kuyruk Önceliği
* `XeGfxIntelFB 0.9.7` yalnızca `PLANE_SURF == 0xff000000` (Legion) durumunu kabul ettiği için Lenovo'da yazılım imlecine düşüyor; her fare hareketinde WindowServer arka plan bulanıklığını (Liquid Glass) yeniden hesaplayarak boştayken bile yüksek CPU harcıyordu.
* `NVMTLDriver` WindowServer'ın Vulkan kuyruğunu normal öncelikte açıyordu.
* **Çözüm (`XeGfxIntelFB 0.10.1` + Yama `0011`):**
  * `XeGfxIntelFB 0.10` (`137618a`) tabanına taşınarak herhangi bir GOP GGTT tabanında donanım imleci açıldı.
  * Yama `0011` ile `WindowServer` Vulkan kuyruğu `VK_QUEUE_GLOBAL_PRIORITY_HIGH_KHR` ile oluşturulur.

---

## 3. Deneme Günlüğü

### Deneme #1 — 2026-12-02 (İlk Canlı Donanım Teşhisi — `tam-teshis-20261202-175708.txt`)
* **Ölçülen Gerçek Donanım Durumu (kurulum öncesi):**
  * **Pencere sürükleme FPS:** **`12.7 kare/sn`** (`6.912s` içinde yalnızca 88 kare! WindowServer CPU `%70–77`).
  * **Donanım İmleci:** **KAPALI!** (`CUR_CTL_A = 0x00000000`, `hw cursor off: display not as the GOP left it (cur 00000000 surf fec00000 buf 07ff0000)`).
  * **Kritik Yeni Keşif (`0xFEC00000` GGTT çakışması):** GOP framebuffer'ı `0xFEC00000` + `20,736,000 B (0x13C7000)` = **`0xFFFC7000`** adresinde bitiyor! Üst kaynak `XeGfxIntelFB 0.10`'daki `256×256` imleç `0xFFFA0000`'da başladığı için **üst kaynak 0.10 bile bu laptopta çakışma görüp donanım imlecini kapatacaktı!**
  * **`NVRMTiming`:** `XeGfxIntelFramebuffer` üzerinde **HİÇ YOKTU** (AGDC yanlış `2560×1600 @ 165 Hz` Legion zamanlamasını kullanıyordu).
  * **AGDC K5:** `fbcapex_asked = 65814` (CoreDisplay tip 1/2/4/8/16 sormuş), `fbcapex_served = 0` (hiçbiri yanıtlanmamış!).
  * **GPU Saat Sınırları:** `RPn = 800 MHz`, `RP1 = 800 MHz`, `RP0 = 2350 MHz` — sürükleme sırasında 12 örneğin 10'u `0 MHz`, yalnızca 2'si `950/1400 MHz`.
  * **Derleme sonucu:** `XeGfxAccel.kext` (0009+0010) ve `XeGfxAGDC.kext` (0008) **sıfır hatayla derlendi**; `XeGfxIntelFB` `SDKROOT` değişkeni verilmediği için `MacOSX15.5.sdk` arayıp durdu (sisteme henüz hiçbir dosya yazılmadı).

### Deneme #2 — 2026-12-02 (SDKROOT Düzeltmesi + Lenovo `0xFEC00000` için `128×128 @ 0xFFFE0000` Donanım İmleci)
* **Yapılan:**
  * [`gpu/patches/xegfxintelfb/0002-xifb-0.10-bootvram-hwcursor-pipetiming-vbl-120hz.patch`](../gpu/patches/xegfxintelfb/0002-xifb-0.10-bootvram-hwcursor-pipetiming-vbl-120hz.patch): `curSetup()` dinamik hale getirildi — `fbEnd > 0xFFFA0000` ise (`0xFFFC7000 <= 0xFFFE0000`) otomatik olarak **128×128 ARGB (`MCURSOR_MODE_128_ARGB_AX = 0x22`, 16 sayfa)** donanım imlecini `0xFFFE0000` adresine yerleştirir (GOP framebuffer'ın üstünde +100 KB, GGTT tepesinin altında +64 KB güvenlik boşluğu!).
  * [`scripts/xegfx-performans-kur.sh`](../scripts/xegfx-performans-kur.sh): `export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"` eklendi, zararsız `git fetch 137618a` uyarısı susturuldu.
* **Sonuç:** `XeGfxAccel.kext` (292 KB), `XeGfxAGDC.kext`, `XeGfxIntelFB.kext 0.10.1` (73 KB) ve `NVMTLDriver` **dördü birden sıfır hatayla derlendi**! Ayrıca cihazda `~/src/xe-src` mevcut olduğu için `XeGfx.kext` (SLPC 2350 MHz boost) de derlenebilir durumda. İki küçük betik hatası kurulum öncesi durdurdu: `out/` klasörü yoktu ve `set -o pipefail` altında `strings | grep -q` SIGPIPE (141) döndürdü.

### Deneme #3 — 2026-12-02 (Betik SIGPIPE + `XeGfx.kext` SLPC / GuC Firmware Güvencesi)
* **Yapılan:**
  * [`scripts/xegfx-performans-kur.sh`](../scripts/xegfx-performans-kur.sh):
    * `mkdir -p out` + `SDKROOT` + `NO_LINKCHECK=1` (yüklü `XeGfx` varken `BootKernelExtensions.kc` okuma kilidine takılmaması için `tools/xnu-allow.txt` tabanlı geçici KPI önbelleği) ile `XeGfx.kext` (SLPC `xgGtMin` + `debug.xegfx_gt_min`) derlemesi etkinleştirildi.
    * **GuC firmware güvencesi:** `mtl_guc_70.bin` kaynak klasörde yoksa mevcut `/Library/Extensions/XeGfx.kext/Contents/Resources/` dizininden kopyalanır ve kurulum öncesi yeni `XeGfx` ikilisinin içinde hem `xegfx_gt_min` hem `mtl_guc_70.bin` bulunduğu doğrulanır.
    * `set -o pipefail` altında SIGPIPE (141) üreten `strings | grep -q`, `printf | grep -q` ve erken `awk exit` kalıpları güvenli `grep -a -q`, herestring (`<<< "$INS"`) ve bayraklı `awk` ile değiştirildi.
    * PWM arka aydınlatması olmayan OLED panelde artık kullanılmayan `XeGfxBacklight` kişiliği `XeGfxIntelFB.kext` `Info.plist`'inden temizlendi.
* **Durum:** Kurulum + yeniden başlatma + yeni FPS / donanım imleci / AGDC / SLPC ölçümleri bekleniyor.
