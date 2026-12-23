# 📊 Lenovo IdeaPad Pro 5i (285H / macOS 26 Tahoe) — Canlı Durum Raporu ve Deneme Günlüğü

> **Son güncelleme:** 2026-12-02 (Antigravity — Faz 1 doğrulandı: **12.7 → 42.3 FPS** (+3.3×), 128×128 donanım imleci + AGDC BGRA/colour + GGTT cache %99.91 + SLPC 2350 MHz; **Faz 2 eklendi**: Yamalar `0012`–`0013` Tile4+CCS render hedefleri & numaralı CB mark'ları)

Bu belge, her geliştirme ve denemede **çalışan özellikleri, çalışmayanları, keşfedilen kök nedenleri, uygulanan yamaları ve doğrulama sonuçlarını** şeffaf biçimde raporlar.

---

## 1. Özellik Durum Matrisi

| Bileşen / Özellik | Durum | Ayrıntı ve Kanıt |
| :--- | :---: | :--- |
| **macOS 26 Tahoe Boot (USB'siz SSD)** | ✅ Çalışıyor | Özel `DSDT.aml` + `x2APIC` `APIC.aml`, `DMAR` drop, `LauncherOption=Full` |
| **CPU & Güç Yönetimi (Core Ultra 9 285H)** | ✅ Çalışıyor (Deneme #11 ile tam hız) | 16 çekirdek, XCPM + `IdeaPadEPP 1.1` (HWP birim düzeltmesi): tek çekirdek **5.39 GHz**, tüm çekirdek P 4.5 / E 4.1 GHz |
| **RAM (32 GB) & NVMe SSD (1 TB)** | ✅ Çalışıyor | PCIe x4 16 GT/s, `NVMeFix`, `SetApfsTrimTimeout=0` |
| **Wi-Fi 7 (Intel BE200 `8086:272B`)** | ✅ Çalışıyor | `AirportItlwm-Tahoe-BE200.kext` + `itlwm_he=1` |
| **Bluetooth (Intel `8087:0036`)** | ✅ Çalışıyor | `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup` |
| **Klavye (PS/2) & Touchpad (I2C `SYNA2BA6`)** | ✅ Çalışıyor | `VoodooPS2Keyboard` + `ArrowLakeHI2C` + `VoodooI2CHID` + Surface/Button Switch |
| **Batarya & Kamera (UVC) & USB** | ✅ Çalışıyor | `SMCBatteryManager`, `USBToolBox` + `UTBDefault` |
| **Intel Arc 140T (`8086:7D51`) Metal + Vulkan** | ✅ Çalışıyor | `WTLIntelGfx` (`137618a`) + `Mesa ANV` + `NVMTLDriver` + SLPC `2350 MHz` (`XeGfx.kext` 4.39 MB + gömülü `mtl_guc_70.bin`) |
| **Donanım İmleci (`128×128 @ 0xFFFE0000`)** | ✅ Çalışıyor | `XeGfxIntelFB 0.10.1` ile doğrulandı: `CUR_CTL_A = 0x00000022`, `CUR_BASE_A = 0xfffe0000`, `hw cursor image 4: ok 32x64` |
| **Pipe A `NVRMTiming` & AGDC K5 BGRA/Colour** | ✅ Çalışıyor | `NVRMTiming (PipeA) 2880x1800`, `k5_bgra=1`, `k5_colour=1`, `colour_answers=12` |
| **GGTT Zero-Copy Flip Önbelleği & VBlank Latch** | ✅ Çalışıyor | **4499/4 (%99.91 isabet)**, `flip_us = 5–7 µs`, `drop = 0`, `fail = 0`, `latch_miss = 0` |
| **60 Hz / 120 Hz Akıcılık (ATNA40HQ01 OLED)** | 🟡 Geliştiriliyor (Faz 2 Test Bekliyor) | **12.7 FPS → 25.0 FPS (60 Hz) → 42.3 FPS (120.01 Hz VRR)**! Faz 2 (`0012`+`0013` Tile4+CCS + selector 13 + `-xe120hz` boot) ile hedef **80–120 FPS** |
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
* **Canlı Donanım Sonuçları (`tam-teshis-20261202-184844.txt`) — Faz 1'in TAMAMI İLK AÇILIŞTA ÇALIŞTI:**
  * **Pencere Sürükleme FPS (+3.3× artış!):**
    * Başlangıç (kurulum öncesi, 60 Hz): **`12.7 kare/sn`**
    * Faz 1 @ 60 Hz: **`25.0 kare/sn`** (`GGTT cache hit/miss = 152/0`, `flip_us = 7 µs`)
    * Faz 1 @ 120 Hz VRR (`VTOTAL=1920`, ölçülen `120.01 Hz`): **`42.3 kare/sn`** (`GGTT cache hit/miss = 255/0`, `flip_us = 7 µs`)
  * **Donanım İmleci:** ✅ **`128×128 ARGB (mode 0x22) at GGTT 0xFFFE0000`** (`CUR_CTL_A = 0x00000022`, `CUR_BASE_A = 0xfffe0000`, `hw cursor image 4: ok 32x64`).
  * **Pipe A `NVRMTiming`:** ✅ **`2880×1800, pixel clock 691761100 Hz, totals 3080×3840, 58.489 Hz`** yayınlandı.
  * **AGDC K5 BGRA + Colour:** ✅ `k5_bgra=1`, `k5_colour=1`, `colour_answers=12`.
  * **GGTT Zero-Copy Önbellek:** ✅ **`4499/4` (%99.91 isabet)**, `flip_us = 5–7 µs`, `drop = 0`, `fail = 0`, `latch_miss = 0`.
  * **SLPC 2350 MHz Boost:** ✅ `XeGfx.kext` (4.39 MB, gömülü `mtl_guc_70.bin`) derlendi & açıldı: `debug.xegfx_gt_min = 2350`, `boosts = 554`.
* **Telemetrinin Ortaya Çıkardığı Kalan 3 Darboğaz (42.3 FPS → 90–120 FPS İçin):**
  1. **`mark_us = 5,661–13,150 µs` (LINEAR render target darboğazı):** `NVMTLDevice.m` tüm WindowServer IOSurface render hedeflerini hâlâ `VK_IMAGE_TILING_LINEAR` (`_hostImg=YES`) olarak açıyor. Intel Arrow Lake ANV üzerinde lineer render hedefine çizmek **Tile4 + CCS_E'den 8–13× daha yavaş**! `mark_us (5.66 ms) + latch_us (2.91 ms) = 8.58 ms > 8.33 ms (120 Hz vblank)` olduğu için her kare 1–2 vblank kaçırıyor (`120 / 3 ≈ 40–42 FPS`).
  2. **`14` adet `101 ms` zaman aşımı (`debug.nvaccel_surface_gpu_timeouts = 14`, `wait_max_us = 101155`):** Tek bitlik surface mark protokolü yüzünden aynı yüzey üzerinde üst üste binen WindowServer CommandBuffer'ları sonraki CB'nin bitmesini bekletip 100 ms takılma (12 kare donma) üretiyor.
  3. **`-xe120hz` boot-arg henüz açık değil:** `SPDisplaysDataType` ve `XeGfxIntelFB` VBL zamanlayıcısı hâlâ `58.48 Hz (17097 µs)` üzerinden çalışıyor (`VTOTAL=1920` yalnızca açılış sonrası dinamik değişmişti).

### Deneme #4 — 2026-12-02 (Faz 2: Tile4+CCS Optimal Shadow Render Hedefleri + Numaralı CB Mark'ları Selector 13 + Doğal `-xe120hz` Boot)
* **Yapılan:**
  * [`gpu/patches/wtlintelgfx/0012-local-accel-numbered-marks.patch`](../gpu/patches/wtlintelgfx/0012-local-accel-numbered-marks.patch) (`XeGfxAccel.kext`):
    * `gSurfPend` 64 yuvalı numaralı tablo (`selector 13`, `debug.nvaccel_surface_gpu_seq_marks`) ile her WindowServer CommandBuffer'ına benzersiz sıra numarası (`seq`) verir.
    * `nvXeAsyncStart()` işlem kuyruğa alındığı andaki `targetSeq = nvSurfLatestSeq(sid)` değerini kaydeder; `nvXeAsyncRun()` yalnızca `seq <= targetSeq` olan mark'ları bekler → üst üste binen yeni CB'lerin 100 ms zaman aşımı ve eski kare takılması tamamen giderilir.
  * [`gpu/patches/wtlintelgfx/0013-local-plugin-opt-shadow-and-numbered-marks.patch`](../gpu/patches/wtlintelgfx/0013-local-plugin-opt-shadow-and-numbered-marks.patch) (`NVMTLDriver`):
    * **Tile4 + CCS_E Optimal Shadow (`_optShadow`):** WindowServer'ın `>= 256×256` BGRA8/RGBA8 `MTLTextureUsageRenderTarget` IOSurface'leri (2880×1800 scanout + tüm büyük bulanıklık/gölge/cam ara hedefleri) artık `VK_IMAGE_TILING_OPTIMAL` + uyumlu `{UNORM, SRGB}` `VkImageFormatListCreateInfo` ile **Intel ANV Tile4 + CCS_E kayıpsız render sıkıştırması** altında çizilir (`8–13×` daha hızlı GPU çizimi!).
    * **Aynı Komut Tamponunda Satır İçi GPU Resolve (`nvmtl_vk_cmd_opt_resolve`):** Her part kapatılırken (`nvmtlSealPartWithSignal`) GPU aynı Vulkan komut tamponu içinde tek bir `vkCmdCopyImageToBuffer` (~0.4 ms) ile lineer IOSurface sayfalarına çözer — ek `vkQueueSubmit` yok, ek fence bekleme yok, ekran görüntüsü %100 sağlam, 2880×1800'de `1800 % 32 != 0` Tile4 tarama uyumsuzluğu riski sıfır!
    * **Çoklu sarmalayıcı paylaşımı + acil kapatma anahtarı:** Aynı `IOSurfaceID`'nin `BGRA8Unorm` ve `BGRA8Unorm_sRGB` görünümleri tek `_optShadow` kökünü paylaşır; `NVMTL_NO_OPT_SHADOW=1` veya `/Library/GPUBundles/.xemtl-no-opt-shadow` ile anında kapatılabilir.
    * **Numaralı CB mark istemcisi (`selector 13`):** `NVMTLEventSync.m` her CB'nin kendi `seq` numarasını alır ve CB biter bitmez hemen serbest bırakır.
  * [`scripts/xegfx-performans-kur.sh`](../scripts/xegfx-performans-kur.sh): Zaten SLPC + `mtl_guc_70.bin` içeren `XeGfx.kext` kuruluysa ~2 dk'lık yeniden derlemeyi atlar (hızlı kurulum ~15 sn); yeni `seq_marks` + `Tile4+CCS opt-shadow` sembollerini doğrular ve `test` çıktısında `seq13` / `timeouts` raporlar.
* **Canlı Donanım Sonuçları (`tam-teshis-20261202-192017.txt`):**
  * **Doğal `-xe120hz` Açılış:** ✅ **BAŞARILI!** `XeGfxIntelFB` açılışta `VTOTAL 3840 -> 1920` uyguladı; `NVRMTiming (PipeA) 2880x1800 @ 120.022 Hz`, `VBL period = 8331 µs`, macOS `SPDisplaysDataType` doğrudan **`2880 x 1800 @ 120.00Hz`** raporluyor!
  * **XGDR Selector 13 Numaralı Mark'lar:** ✅ **%100 AKTİF!** `marks = 7470`, `seq_marks = 7470` — zaman aşımı sayısı **`14 → 1`** düştü!
  * **SLPC 2350 MHz Canlı Saat:** ✅ `debug.xegfx_gt_act = 2350 MHz`, `debug.xegfx_gt_min = 2350 MHz`.
  * **Kalan Gizem (Derin Profil Gerekiyor):**
    * `mark_us` hâlâ **`5,550–5,668 µs`** (Deneme #3'teki `5,661 µs` ile birebir aynı!) ve `latch_us = 6,611–8,715 µs` (> `8,331 µs` 120 Hz vblank süresi!), `dt_us = 41–100 ms`, sürükleme **`33.5` / `24.5 FPS`** ölçüldü.
    * İki hipotez doğrulanacak: (1) WindowServer'ın scanout yüzeyi `BGR10A2` / `RGBA16F` / `usage=0` (`MTLTextureUsageUnknown`) olduğu için `_optShadow` devreye hiç girmemiş olabilir; (2) `IOSleep(1)` tabanlı `latch` beklemesi + WindowServer içindeki CPU/GPU pass süresi tam olarak nerede harcanıyor?

### Deneme #5 — 2026-12-02 (Derin Pass-Time + NVMTL Syslog + A/B Latch + WindowServer CPU Profili)
* **Yapılan:**
  * [`scripts/xegfx-profil.sh`](../scripts/xegfx-profil.sh) eklendi (reboot gerekmez, 12 sn):
    1. `WindowServer` `NVMTL:` syslog satırlarını okur (`opt-shadow`, `own pages`, `HIGH_KHR`, `surface-in`, piksel formatları).
    2. `/tmp/nvmtl-passtime-request` ile `NVMTLDriver` içindeki donanım GPU zaman damgası (`VkQueryPool`) profilini açar ve her render pass'ın `(W×H, VkFormat)` başına gerçek `gpu_us` süresini döker.
    3. Canlı sürükleme sırasında `latch=1` ve `latch=0` A/B karşılaştırması yapar (sonra `latch=1`'i geri yükler).
    4. 1 saniyelik `sample WindowServer` ile WindowServer'ın en sıcak CPU fonksiyonlarını listeler.
* **Canlı Profil Sonucu (`profil-20261202-192711.txt`) — BÜYÜK KEŞİF:**
  * `latch=1`: **21.0 FPS**, `WS CPU = %92.3–99.1`, `mark_us = 13.5 ms`, `latch_us = 0.51 ms`
  * `latch=0`: **23.3 FPS**, `WS CPU = %88.0–102.3`, `mark_us = 4.69 ms`, `latch_us = 0 ms`
  * **KESİN TESPİT:** Darboğaz artık vblank latch veya display flip değil! **`WindowServer` tek çekirdekte `%98–102` CPU'ya çakılıyor** (kare başına ~40 ms CPU!). `sample` sürükleme bittikten sonra alındığı için boş çıktı; [`scripts/xegfx-profil.sh`](../scripts/xegfx-profil.sh) tam sürükleme anında (`%99` CPU sırasında) 3 sn `sample` alacak ve `log show --info --debug` ile `NVMTL` loglarını okuyacak şekilde güncellendi.
* **Sürükleme Anı Stack Sample Sonucu (`profil-cpu-20261202-192943.txt`) — SUÇÜSTÜ YAKALANDI!**
  * `ws_main_thread` içindeki `CARenderOGLRenderDisplayWithOptions` (197 örnek) süresinin tam **81 örneği (%41'i!)** tek bir çağrıda kilitliydi:
    ```
    -[NVMTLRenderCommandEncoder setFragmentTexture:atIndex:] -> nvmtl_surface_in_for_cb
    ```
  * **İki Somut Kök Neden:**
    1. Yama `0013` v1 eşiği `w >= 256 && h >= 256` olduğu için WindowServer'ın **sadece okumak** üzere `MTLTextureUsageRenderTarget` ile açtığı uygulama pencerelerine (Finder/Terminal/Safari) de `_optShadow` verdi → uygulama her yenilediğinde `setFragmentTexture` içinde senkron `vkQueueSubmit + vkWaitForFences` (tüm GPU kuyruğunu boşaltan kilitlenme!) tetiklendi.
    2. `nvmtlSurfaceOutInline` içindeki `IOSurfaceLock(0)/Unlock(&seed)` çağrısı, bir sonraki CB encode edilirken `IOSurfaceGetSeed()` değerini değiştirip `nvmtl_surface_pending_write()` eşleşmesini bozdu ve her karede 20.7 MB senkron upload başlattı!
  * Ayrıca `Thread_14913` (`vkWaitForFences`) yalnızca `90/991` örnek (%9) harcadı → **Tile4+CCS ile GPU tarafı zaten ~3 ms'ye inmiş durumda!**

### Deneme #6 — 2026-12-02 (Yama `0014`: `setFragmentTexture` Kilidini Sıfırlama + Satır İçi GPU Upload + Tarama Satırı Hassas 120 Hz Latch + `-O2`)
* **Yapılan:**
  * [`gpu/patches/wtlintelgfx/0014-local-opt-shadow-fullscreen-inline-upload-and-scanline-latch.patch`](../gpu/patches/wtlintelgfx/0014-local-opt-shadow-fullscreen-inline-upload-and-scanline-latch.patch):
    1. **Yalnızca tam ekran kompozitör hedeflerine `_optShadow` (`w >= 2560 && h >= 1600`):** Finder/Terminal/Safari uygulama pencereleri sıfır kopyalı `_hostImg` kalır → `setFragmentTexture` içinde `0 ms` bekleme.
    2. **Kilit-siz hızlı yol + satır içi `nvmtl_vk_cmd_opt_upload`:** `nvmtl_surface_in_for_cb` güncel `_optShadow` yüzeyinde 3 ns'de döner; ilk kullanımda bile ayrı `vkQueueSubmit + vkWaitForFences` yerine aynı CB içine satır içi `vkCmdCopyBufferToImage` yazar.
    3. **`nvmtlSurfaceOutInline` seed yarışı kaldırıldı:** `_optShadow` üzerinde write-lock/seed artırımı kaldırılarak üst üste binen CB'lerdeki 20.7 MB gereksiz upload yarışı tamamen önlendi.
    4. **Tarama satırı (`PIPE_DSL`) hassas 120 Hz VBlank Latch (`nvXeZcLatched`):** Vblank'a 250 satır (~1 ms) kala `IOSleep(1)` yerine `IODelay(25)` kullanarak `1.5 ms`'lik vblank taşması (`latch_us = 8.7 ms`) `< 25 µs` hassasiyete indirildi.
  * [`scripts/xegfx-performans-kur.sh`](../scripts/xegfx-performans-kur.sh): `NVMTLDriver` `-O1` yerine **`-O2`** ile derlenir.
  * [`scripts/xegfx-profil.sh`](../scripts/xegfx-profil.sh): Kullanıcı geri bildirimi (*"fare neredeyse atlaya atlaya gidiyor"*) üzerine sürükleme/fare hareketi sırasında canlı `CUR_CTL_A (0x70080) @ CUR_POS_A (0x70088)` donanım imleci kaydı eklendi.
    * **Neden şu an fare atlıyor?** (1) Laptopta henüz `0014` kurulu değil — hâlâ `ws_main_thread`'i 40+ ms kilitleyen (21 FPS / %99 CPU) `0013` v1 çalışıyor; `ws_main_thread` kilitlenince fare olayları da saniyede sadece ~21 kez işleniyor. (2) Ek olarak `0014` kurulumu sonrası `-vi2c-force-polling` touchpad polling akıcılığı (harici fare vs touchpad) ve canlı `CUR_CTL_A` durumu doğrulanacak.
* **Durum:** Yama `0014` kuruldu (`22:51`) ve canlı ölçümler (`tam-teshis-20261202-225638.txt`, `profil-cpu-20261202-225624.txt`) + masaüstündeki 120 FPS video (`IMG_2485.MOV`) incelendi.

### Deneme #7 — 2026-12-02 (120 FPS Video + Kontrollü Benchmark + GERÇEK Kök Nedenlerin Keşfi & Faz 3: Yama `0015` + Mesa ANV `0033`)
* **120 FPS Video (`IMG_2485.MOV`) & Canlı Ölçüm Analizi (`22:56`):**
  * 120 FPS (1399 kare) kamera kaydının kare-kare analizinde donanım imlecinin (`CUR_CTL_A = 0x22 @ 0xFFFE0000`) yırtılmasız ve akıcı ilerlediği, ancak sürüklenen Terminal penceresinin her **4–7 karede bir** (33–58 ms aralıkla, ~18–25 FPS) atlayarak arkasından sıçradığı doğrulandı.
  * Kontrollü otomasyon testi (`smallopaque` 300×200 vs `bigopaque` 1000×700 vs `bigblur` 1000×700):
    * `smallopaque`: **61.3 FPS**, `mark_us = 4.5–21.6 ms`, `WS_CPU = %80–105`
    * `bigopaque` (opak tek renk!): **38.3 FPS**, `mark_us = 10.8–46.5 ms`, `dt_us = 241 ms` (çeyrek saniye donma!), `WS_CPU = %80–100`
    * `bigblur` (Liquid Glass HUD): **45.9 FPS**, `mark_us = 12.9–32.0 ms`, `WS_CPU = %80–96`
    * Gerçek Terminal sürükleme (`tam-teshis-20261202-225638.txt`): **18.4 FPS**, `WS_CPU = %105–223`, `mark_us = 13.4–27.7 ms`, `GPU MHz = 0 0 0 0 2350 0 0 0 0` (GPU çekirdek kilidi beklerken RC6 uykusuna düşüyordu!).
* **Keşfedilen 4 Asıl Kök Neden (18–45 FPS → 100–120 FPS):**
  1. **KRİTİK (10–35 ms/kare!): Eksik IOSurface Host-Import Önbelleği (`nvmtl_vk_surface_host_get`/`put`):** `WTLIntelGfx-perf` içinde her pencere ve tarama yüzeyi için `WindowServer` her karede yeni `MTLTexture` + yeni `IOSurfaceRef` açıp kapattığından, her karede yeni `i915 GEM_USERPTR` nesneleri üretilip `XeGfx.kext` içinde **5.000–13.000 fiziksel sayfa** yeniden pinleniyor (~2 µs/sayfa = 10–26 ms!) ve PPGTT'ye bağlanıyordu (`debug.xegfx_mem misses = 1.551.044`) — üstelik tümü `@synchronized([NVMTLCommandBuffer class])` kilidi altında! Bu yüzden `2000×1400` opak tek renk pencere bile 33–46 ms sürdü.
  2. **KRİTİK (2–5 ms/kare!): Zayıf `_optShadow` Önbelleği + `IOSurfaceRef` İşaretçi Eşleştirme Hatası:** `optCache` zayıf tablo (`strongToWeak`) olduğu ve `opt->_surf == surf` adres karşılaştırması yaptığı için `WindowServer` aynı `IOSurfaceID`'yi yeni `IOSurfaceRef` ile açtığında 21 MB Tile4+CCS `VkImage` her karede yıkılıp yeniden ayrılıyor ve 20.7 MB yeniden yükleniyordu.
  3. **BÜYÜK: Eksik 64 MiB Image Arena (Her `execbuffer`'da ~300 BO!):** `ANV` her `VkDeviceMemory` BO'sunu her `execbuffer`'a eklediği için küçük/orta dokuların her birinin ayrı `vkAllocateMemory` olması çekirdek `execbuffer` doğrulamasını ve `gem_create`/`mmap` ioctl sayısını katlıyordu.
  4. **BÜYÜK (%-32.9 GPU döngüsü): Mesa ANV `0033` Eksikliği:** Kurulu `libvulkan_intel.dylib` (`Mesa 26.3.0-devel bffd91947e`) üzerinde ArrowWhatever `0033` (adres tablosu arkası `UBO_POINTER` + salt okunur `SSBO` push sabitleri; `WindowServer` parça gölgelendiricilerinde `1224 → 167` SEND, `-32.9%` GPU döngüsü) yoktu.
* **Yapılan (Faz 3 — Yama `0015` + Mesa ANV `0033`):**
  * [`gpu/patches/wtlintelgfx/0015-local-surface-host-cache-opt-shadow-pool-and-image-arena.patch`](../gpu/patches/wtlintelgfx/0015-local-surface-host-cache-opt-shadow-pool-and-image-arena.patch) (`NVMTLDriver`):
    1. **96 yuvalı `(IOSurfaceID, allocSize)` host-import önbelleği (`nvmtl_vk_surface_host_get`/`put`)** — 2 sn boşta kalma TTL + 768 MiB sınır (`XEMTL_NO_SURFACE_CACHE=1` / `.xemtl-no-surface-cache` kapatma anahtarı).
    2. **64 yuvalı 2 sn güçlü tutulan WindowServer yüzey & `_optShadow` havuzu (`g_ws_surf_keep`)** + `IOSurfaceGetID` bazlı `optCache` eşleştirmesi + `MTLTextureUsageUnknown (0)` desteği.
    3. **64 MiB Image Arena (`nvmtl_arena_*`, ≤ 8 MiB görüntüler)** (`XEMTL_NO_ARENA=1` / `.xemtl-no-arena` kapatma anahtarı).
    4. `nvmtl.execution` gönderim/tamamlama kuyruğu `QOS_CLASS_USER_INTERACTIVE` önceliğine yükseltildi.
  * [`gpu/patches/mesa/0033-mesa-anv-xemtl-residency-pointer-push.patch`](../gpu/patches/mesa/0033-mesa-anv-xemtl-residency-pointer-push.patch) (`libvulkan_intel.dylib` — Mesa `bffd91947e`):
    * Temizce uygulanıp `ninja` ile sıfır hatayla derlendi, `install_name_tool` + ad-hoc `codesign` ile `/Users/mac/src/XeGfx-build-perf/mesa/libvulkan_intel.dylib` olarak hazırlandı (`XEMTL_PTR_PUSH_*` ve `XEMTL_SSBO_PUSH` doğrulandı).
  * [`scripts/xegfx-performans-kur.sh`](../scripts/xegfx-performans-kur.sh): Reboot gerektirmeyen **`hizli-kur`** (yalnızca `NVMTLDriver` + `libvulkan_intel.dylib` yedekle/kur + `WindowServer` yeniden başlat) ve **`hizli-geri`** komutları eklendi.
* **Faz 3 Canlı Ölçüm (`23:46`, yalnızca `NVMTLDriver 0015 + Mesa 0033`):**
  * `smallopaque`: `61.3 → 69.8 FPS` (`mark_us = 6.3–9.5 ms`), `bigopaque`: `38.3 → 53.1 FPS` (`+39%`), `bigblur`: `44.6 FPS` (bir adet `200.3 ms` zaman aşımı).
  * **Doğrudan Vulkan mikro-benchmark (Arc 140T donanımı, `2880×1800`):** `tile4→tile4 = 0.35 ms`, `opt_resolve (tile4→hostBuf) = 1.20 ms`, `tile4→linear = 2.45 ms`, `vkQueueSubmit = 0.25 ms` — yani GPU donanımının kendisi son derece hızlı!
  * **Bulunan Yeni Kök Neden (`WindowServer` syslog'da suçüstü):**
    * `NullMoth: reflection: GPUPass has no AIR` + `marks = 4.00/flip` (her karede 2 tam ekran CB!).
    * Nedeni: Yama `0008` içinde `nvrm-agdc-k5.h` satır `105–110` düzlem ölçekleyici boyut tablolarına `0x10000 / 2` (Apple ICL BGRA grubu) yerine eski `0x70007 / 0` değerini bırakmış → `CoreDisplay` her karede fazladan tam ekran `2880×1800` **`GPUPass`** çalıştırmaya devam etmiş!
* **Yama `0016` ([0016-local-agdc-planescaler-bgra-and-nvmtl-live-telemetry.patch](file:///Users/mac/tahoe-perf/gpu/patches/wtlintelgfx/0016-local-agdc-planescaler-bgra-and-nvmtl-live-telemetry.patch)):**
  1. `XeGfxAGDC` (`nvrm-agdc-k5.h`): `e+0x34/0x38` ve `e+0x1bc/0x1c0` alanları Apple ICL BGRA düzenine (`0x10000` / `2`) düzeltildi → her karedeki fazladan tam ekran `GPUPass` kaldırılır.
  2. `NVMTLDriver`: Canlı röntgen telemetrisi (`NVMTL-SURF`, `NVMTL-STAT`, `NVMTL-PASS` — `nvlog_raw` üzerinden `/usr/bin/log show` ile okunabilir) eklendi; kalan her milisaniye (`sub_us`, `wait_us`, `opt_res`, `opt_up`, `surfin`, `hc`, `arena` ve en yavaş GPU pass'ları) kesin olarak görülecek.
* **Durum:** `XeGfxAGDC.kext` + `NVMTLDriver` (`0016`) kuruldu ve yeniden başlatma sonrası canlı ölçüm + tam `WindowServer` CPU örneklemesi (`sample WindowServer 2`) alındı.

### Deneme #8 — 2026-12-03 (0016 Canlı Röntgen & `sample WindowServer` Sonuçları + 3 GERÇEK Kök Nedenin Kesin İspatı → Yama `0017`)
* **İyileşti mi? Ne kadar iyileşti? (Kontrollü 3 Modlu Hareketli Pencere Testi):**
  | Test Modu | Öncesi (`0014`) | Faz 3 (`0015` + Mesa `0033`) | `0016` (AGDC + Röntgen) |
  | :--- | :--- | :--- | :--- |
  | `smallopaque` (`300×200`) | 61.3 FPS (`mark_us` 4.5–21.6 ms) | **69.8 FPS** (`mark_us` 6.3–9.5 ms) | 59.5 FPS (`mark_us` 1.2–14.4 ms, `marks/flip=4.02`) |
  | `bigopaque` (`1000×700`) | 38.3 FPS (`mark_us` 10.8–46.5 ms, `dt_us` 241 ms) | **53.1 FPS** (`mark_us` 10.7–19 ms) | **52.4 FPS** (`mark_us` 4.8–18 ms, `marks/flip=3.89`) |
  | `bigblur` (`1000×700` HUD) | 45.9 FPS (`mark_us` 12.9–32 ms) | 44.6 FPS (`mark_us` 12.8–16.3 ms) | 46.2 FPS (`mark_us` 5.0–27.9 ms, `WS_CPU` %150–198) |
  * **Özet:** En büyük donmalar (`241 ms` çeyrek saniye takılma, `bigopaque` 38 → 53 FPS, `surfin=0`, `opt_up=0`, `arena=251/2`) iyileşti; **ANCAK** hâlâ 46–53 FPS'te kaldığı ve `WindowServer` CPU %150–198'e vurduğu için gözle bakıldığında sürükleme hâlâ belirgin şekilde takılmalı/atlamalı görünüyor.
* **Canlı Röntgen (`NVMTL-STAT` + `NVMTL-SURF` + `NVMTL-PASS`) ve `sample WindowServer 2` ile %100 İspatlanan 3 Kalan Kök Neden:**
  1. **KÖK NEDEN #1 — Salt-Okunur Bellek Tamponu Yüzünden GPU Ardışık Gönderiminin (`nvmtlSubmitAhead`) %88 KİLİTLENMESİ + Her Gönderimde 1 MB Gereksiz `memcpy`:**
     * `WindowServer` her karede kullandığı **4 adet salt-okunur (read-only)** bellek bloğunu (`1.007.616 B ≈ 1 MB` + 8 KB + 16 KB + 16 KB) `newBufferWithBytesNoCopy:` ile veriyor. `nvmtl_vk_buffer_import_host()` bu sayfalar yazılabilir olmadığı için `-1` döndürüyor, `NVMTLDevice_contract.m` de bunu kopyalayıp `b->_hostPtr` set ediyor.
     * `b->_hostPtr != NULL` olduğu için `NVMTLEventSync.m:565` tüm `WindowServer` komut tamponlarının **%88'ine `part->hasHostCopies = YES`** damgası vuruyor ve `NVMTLEventSync.m:596` (`if (hold && part->hasHostCopies) return NO;`) **ardışık gönderimi (`nvmtlSubmitAhead`) tamamen bloke ediyor!**
     * `sample WindowServer 2` kanıtı: `nvmtl.execution` iş parçacığında **585** örnek senkron `nvmtl_vk_submit_wait_at` beklerken yalnızca **77** örnek ardışık `nvmtl_gsub_finish` çalışabilmiş; **`ws_main_thread` %7.2 oranında `commitAndWaitUntilSubmitted → __psynch_cvwait` kilidinde donmuş** ve her CB gönderiminde asla değişemeyen salt-okunur 1 MB bellek tekrar tekrar `memcpy` edilmiş!
  2. **KÖK NEDEN #2 — Her Karede İKİ KEZ Tam Ekran (`2880×1800` = 20.7 MB) `opt_resolve` = `2 × 2.50 ms = 5.00 ms` ÇÖP GPU Süresi!**
     * Çıplak Vulkan gerçek-piksel testi (`vk_bench_real`): Boş CB `submit + wait = 0.17 ms`, `Tile4→Tile4 = 0.35 ms`; ancak sıkıştırılamayan gerçek masaüstü piksellerinde `2880×1800` `Tile4+CCS → linear hostBuf` (`opt_resolve`) tek başına **`gpu_ts = 2.06 ms`, `wait = 2.50 ms`** sürüyor!
     * `NVMTL-PASS` + `marks/flip = 3.89–4.02`: Her karede `2880×1800` tarama yüzeyine **2 ayrı CB** dokunuyor (CB #1: QuartzCore 31 pass ~2 ms → **2.50 ms tam ekran resolve**; CB #2: SkyLight 1 pass `fs=bc904a2a` `285 µs` → **İKİNCİ 2.50 ms tam ekran resolve!**). Küçücük imleç yanıp sönmesinde (`153 µs` GPU işi) bile her kare `4.6–6.8 ms` tam ekran 20.7 MB kopyalama yapılıyordu!
  3. **KÖK NEDEN #3 — `ws_main_thread` CPU'sunun %49'unu Yakan Descriptor Set Tahsis/Sıfırlama (`_platform_bzero`) ve Ölü `dirty_only` Kodu!**
     * `sample WindowServer 2` (1180 örnek / 2 sn): `ws_main_thread` tek başına bir CPU çekirdeğinin **%65.9'unu (~12.6 ms/kare!)** tüketiyor. Aktif 344 CPU örneğinin dağılımı:
       * `anv_descriptor_set_write_image_view` (**46**), `_platform_bzero` (**40** — 321-binding descriptor setleri her tahsiste `32 × 25 KB = 800 KB` sıfırlanıyor!), `anv_AllocateDescriptorSets` (**23**), `nvmtl_snapshot_set_md` (**21**), `anv_descriptor_set_write_buffer` (**10**) = **toplamda aktif WS CPU'sunun neredeyse yarısı!**
     * **Upstream Hata Keşfi #1:** Her CB başlarken `pvkAllocateDescriptorSets(..., 32, ...)` ile 32 adet 321-binding set tahsis edilip **800 KB `_platform_bzero`** yapılıyor; CB bitince (2–30 tanesi hiç kullanılmamış bile olsa!) tümü `pvkFreeDescriptorSets` ile atılıp 4 ms sonraki CB'de baştan sıfırlanıyordu!
     * **Upstream Hata Keşfi #2 (`nvmtl_vk.c:3398`):** `if (live && nvmtl_dirty_only_on())` koşulunda `live` zaten `!t->dirty[which]` şartına bağlı olduğu için, tek bir doku değiştiğinde (`t->dirty == 1`) `live` her zaman `0` oluyor ve değişmeyen dokuları kopyalaması gereken `VkCopyDescriptorSet` kodu **ÖLÜ KOD** olarak kalıp tüm dokuları baştan `anv_descriptor_set_write_image_view` ile yeniden yazıyordu!
* **Yapılan — Yama `0017` ([0017-local-ro-hostptr-dirty-opt-resolve-and-desc-recycle.patch](file:///Users/mac/tahoe-perf/gpu/patches/wtlintelgfx/0017-local-ro-hostptr-dirty-opt-resolve-and-desc-recycle.patch)) — Yalnızca Kullanıcı Alanı (`NVMTLDriver`, REBOOT GEREKMEZ!):**
  1. **Salt-Okunur `_hostRO` Desteği (`nvmtl_vk.c` + `NVMTLDevice_contract.m` + `NVMTLObjects.m` + `NVMTLEventSync.m`):** Salt-okunur `newBufferWithBytesNoCopy` tamponları bir kez kopyalanır (`_hostRO = YES`), `_hostPtr`/`_hostDealloc` güvenle korunur ama `hasHostCopies` tetiklenmez ve her gönderimde 1 MB `memcpy` atlanır → **`nvmtlSubmitAhead` %100 açılır!**
  2. **Kirli Dikdörtgen (Dirty-Rect) `opt_resolve` (`nvmtl_vk_cmd_opt_resolve_rect`):** `MTLLoadActionLoad` render geçişlerinde `_optShadow` hedeflerine yapılan çizimlerin `setScissorRect:` birleşimi takip edilir ve yalnızca değişen (4 px hizalı) alan çözülür (`0` çizimli geçişte resolve tamamen atlanır; `Clear`/blit/scissorsz çizimde tam ekran güvenli yedek). Kapatma anahtarı: `XEMTL_NO_DIRTY_RESOLVE=1` veya `/private/tmp/xemtl-no-dirty-resolve`.
  3. **Descriptor Set Geri Dönüşüm Havuzu (`g_desc_free[1024]`) + `dirty_only` Hatası Düzeltmesi + `__builtin_ctzll` Bitscan:**
     * Tamamlanmış CB'lerin (`g_setLayout`) descriptor setleri ve kullanılmamış `dcache` setleri `pvkFreeDescriptorSets` ile yok edilmek yerine `g_desc_free` havuzundan yeniden kullanılır → `anv_AllocateDescriptorSets` + `_platform_bzero` **~0'a iner!** (Kapatma anahtarı: `XEMTL_NO_DESC_RECYCLE=1`).
     * `nvmtl_vk.c:3398` `live` → `(live || was)` düzeltilerek `VkCopyDescriptorSet` aktif edildi.
     * `nvmtl_snapshot_set_md` 193 adımlık lineer döngüsü `__builtin_ctzll` bit taramasına geçirildi.
  4. **Genişletilmiş Canlı Röntgen (`NVMTL-STAT`):** `ahead=ok/hold`, `opt=N(pct%,skip=M)`, `drec=hits/allocs` alanları eklendi.
* **Durum:** `0017` kuruldu ve canlı doğrulandı!

### Deneme #9 — 2026-12-03 (Yama `0017` Canlı Doğrulama + `[?]` Simge Kök Nedeni + YouTube Kernel Panic + Fare/Touchpad İspatı)
* **Yama `0017` Canlı Röntgen (`NVMTL-STAT`) & Donanım Doğrulaması:**
  * `ahead=114/0` (**%100 SubmitAhead**, `0` kilitlenme!), `drec=135648/480` (**%99.65 descriptor geri dönüşümü**), `avg_sub=422 µs`, `avg_wait=1.7–2.7 ms`, `anv_AllocateDescriptorSets` **23 → 0**, `_platform_bzero` **40 → 10**, `anv_descriptor_set_write_image_view` **46 → 8**.
  * Donanım doğrulaması: Gerçek panel `PIPE_FRMCOUNT_A = 120.30 Hz`, `CVDisplayLink = 120.0 Hz (p50=8.31 ms)`, donanım imleci `CUR_CTL_A = 0x22 @ 0xFFFE0000` ve yazılım `CGEvent(mouseMoved)` ile **`CUR_POS_A = 130.0 Hz (p50=6.99 ms)`**! Kullanıcı da yazılım hareketinin **atlamadan akıcı** gittiğini gözle doğruladı.
* **Sistem Ayarları `[?]` Simgeler & Yavaş Uygulamalar Menüsü Kök Nedeni (ÇÖZÜLDÜ):**
  * `/Library/GPUBundles/nvmtl-allow.txt` içinde yalnızca 6 süreç vardı; macOS 26 Tahoe'nun Liquid Glass simgelerini Metal ile çizen **`iconservicesagent`** izinli olmadığı için sürekli `IconRendering.TextureIOError Code=6` verip **%184.4 CPU** yakıyor ve tüm Sistem Ayarları simgelerini `[?]` bırakıyordu.
  * `!iconservicesagent` ve `!Spotlight` eklenince `TextureIOError Code=6` tamamen kayboldu ve `iconservicesagent` CPU **%184.4 → %0.0**'a düştü.
* **YouTube Kernel Panic Kök Nedeni (`Kernel-2026-12-03-004613.panic` — ÇÖZÜLDÜ):**
  * Deneme sırasında `nvmtl-allow.txt` geçici olarak `!*` yapıldığında Safari/WebKit.GPU/VTDecoder/arka plan süreçleri aynı anda `XeGfx.kext` içine `i915_gem_execbuffer2_ioctl → _shmem_sg_alloc_table` yükü bindirince `XeGfx 0.0.48` çekirdek yarışına (`vm.permanent` page fault) girip dondu/panic attı.
  * **Kalıcı Çözüm:** `/Library/GPUBundles/nvmtl-allow.txt` güvenli açık listeye sabitlendi (`!WindowServer`, `!Terminal`, `!Finder`, `!Dock`, `!System Settings`, `!iconservicesagent`, `!Spotlight` — `Safari`/`WebKit.GPU`/`!*` KAPALI!). YouTube artık `XeGfx` çökmeden çalışır.
* **Sıradaki Adım (Fiziksel Touchpad & Fare Atlama Ölçümü):**
  * Ekran (120.3 Hz) ve donanım imleci (`CUR_POS_A` 130 Hz) yazılım hareketinde atlamadığı halde fiziksel touchpad (`SYNA2BA6`, `-vi2c-force-polling`) ve harici farede atlama görülmesinin kesin hızını ölçmek için `/tmp/hid_hz` aracı hazırlandı (fiziksel olay Hz ve `ms` aralık dağılımı ölçülecek).

### Deneme #10 — 2026-12-19 (Temiz Kurulum + SLPC 2350 MHz `XeGfx.kext` + Native GPIO `INTC105E` + Yama `0018` / Mesa `0034` İkon Düzeltmesi + OLED Parlaklık)
* **Doğrulanan Donanım & Performans Sonuçları (macOS 26.7.3 `25G342`):**
  * **Native `INTC105E` (`VoodooGPIOMeteorLakeP`) Touchpad:** `-vi2c-force-polling` olmadan donanım GPIO kesmesiyle çalışıyor (`~112–117 Hz` touchpad, `~169.2 Hz` harici fare, `p50=5.69–5.92 ms`).
  * **SLPC 2350 MHz + Zero-Copy `XeGfx.kext`:** FreeBSD `main` + `drm-kmod` (`c16de0f`) üzerinden hem `xgFlipInit/Map/Unmap` hem `xgGtMin` (`debug.xegfx_gt_min=2350`, `debug.xegfx_gt_act=2350`) + gömülü `mtl_guc_70.bin` ile sıfırdan derlenip doğrulandı (`0` yeni tanımsız KPI sembolü). `gpu/binaries/Extensions/XeGfx.kext` bu sürümle güncellendi; `ThinkBookPerf.app` tam çalışır.
  * **Zero-Copy GGTT Flip & 120 Hz:** `2880×1800 @ 120.00 Hz`, `zcflip=1`, `cache=4952/4 (%99.92)`, `flip_us=3–8 µs`, `drop=0`, `fail=0`, `mark_us` 17.7 ms (800 MHz) → `1.95–4.58 ms` (2350 MHz).
  * **İkon Bozulması & Doku Sızması Kök Nedeni (`0018` + Mesa `0034`):** `iconservicesagent` aynı boyuttaki ikonları art arda çizerken `bpark` (tampon yeniden kullanım havuzu), asenkron `nvmtlSubmitAhead`, `0015` 64 MiB Image Arena (Arrow Lake Flat-CCS), `0015` IOSurface host cache, `0017` descriptor recycle ve `Mesa 0033` `SSBO/PTR push` yüzünden bir ikonun dokusu sıradaki ikona sızıyordu (`Blip`→`Books`, `Maps`→`Photos`). Tüm bu optimizasyonlar **yalnızca `WindowServer`** sürecine sınırlandı (`0018` + `0034`) ve `nvmtl-allow.txt` yalnızca `!WindowServer` + `!iconservicesagent` olarak sadeleştirildi.
  * **OLED Parlaklık:** `CGSetDisplayTransferByTable` (256-adımlı gamma/LUT) çalışıyor; **MonitorControl 4.4.0** ile OLED ekran parlaklığı rebootsuz kontrol edilebiliyor.
  * **USB'siz Boot (Lenovo UEFI):** `EFI/OC` SSD'ye (`disk0s1`) kurulduktan sonra Lenovo BIOS'u `\EFI\BOOT\BOOTx64.efi`'yi otomatik taramadığı için Fedora'dan `efibootmgr -c -d /dev/nvme0n1 -p 1 -L "OpenCore" -l '\EFI\OC\OpenCore.efi'` veya Windows Yönetici CMD'den `bcdedit` ile UEFI NVRAM girdisi bir kez eklenmelidir.
  * **Yeni Scriptler:** [`scripts/tam-performans-kur.sh`](../scripts/tam-performans-kur.sh), [`scripts/xegfx-zcflip-kext-duzelt.sh`](../scripts/xegfx-zcflip-kext-duzelt.sh), [`scripts/xegfx-ikon-ve-slpc-fix.sh`](../scripts/xegfx-ikon-ve-slpc-fix.sh), [`scripts/ikon-duzelt-rebootsuz.sh`](../scripts/ikon-duzelt-rebootsuz.sh).

### Deneme #11 — 2026-12-19 (CPU: XCPM HWP Birim Hatası — `IdeaPadEPP 1.1`)
* **Belirti:** Tam yükte bazı çekirdekler **~0.5 GHz**'te takılı, diğerleri **~3.3–3.8 GHz** tavanında; turbo hiç yok. macOS P/E çekirdek ayırt etmediği için WindowServer yavaş çekirdeğe düştüğünde kare 7–10× uzuyor.
* **Kök neden (MSR okumasıyla kanıtlandı):** XCPM `IA32_HWP_REQUEST`'e (0x774) `max=54`, `desired` ve `EPP=0x80` alanlarını **100 MHz birimi** varsayarak yazıyor. Arrow Lake'te `HWP_CAPABILITIES.highest`: P-çekirdek **87** (5.4 GHz ≈ 62 MHz/birim), E-çekirdek **63**, LP-E **25**. Sonuç: `max=54` → ~3.3 GHz tavan, `desired=8` → ~0.5 GHz. BIOS sınırları sağlıklı: **PL1 100 W / PL2 115 W**.
* **Çözüm:** [`cpu/IdeaPadEPP`](../cpu/IdeaPadEPP) kext'i XCPM'in kendi `_xcpm_hwp_enabled` bayrağını 0 yapar (XCPM o zaman HWP açıkken yok sayılan `PERF_CTL`'e yazar) ve her çekirdeğe bir kez `max = kendi highest`, `desired = 0` (donanım otonom), `EPP = 0x20` yazar. Bekçi her 2 sn yalnızca bayrağı okur — periyodik rendezvous yok (XeGfx ile panik riski).
  * Adresler **BootKernelExtensions.kc** içinden alınır (çıplak `kernel` dosyasında `__DATA` farklı kaydırıldığı için ilk denemede doğrulama başarısız oldu ve kext tasarlandığı gibi hiçbir şey yazmadı). Kext KASLR kaymasını `printf`'ten hesaplar ve `movl $1, _xcpm_hwp_enabled(%rip)` komutunun baytlarıyla bayrağı çapraz doğrular.
  * Açılış servisi `org.local.ideapad-epp` (60 sn sonra uygular). Donma/panik koruması: `epp.pending` kalırsa sonraki açılışta otomatik `epp.disabled`.
* **Ölçüm (pilde, aynı açılış, [`epp-test-20261219-051534.txt`](epp-test-20261219-051534.txt)):**

  | | XCPM varsayılanı | IdeaPadEPP 1.1 |
  | :--- | :---: | :---: |
  | Tek iş parçacığı (en yüksek) | 2.84–3.29 GHz | **5.39 GHz** |
  | 16 iş parçacığı, P-çekirdek | 0.5 / 2.2 / 5.0 GHz (dağınık) | **4.52 GHz** |
  | 16 iş parçacığı, E-çekirdek | 2.5–3.8 GHz | **4.14 GHz** |
  | Yükte 0.5 GHz'te takılı çekirdek | 4 | **0** |
* **Komutlar:** `sudo bash cpu/epp-kur.sh` (kur) · `kapat` / `ac` · `adres` (macOS güncellemesinden sonra) · `geri` (tamamen kaldır). EPP: `/Library/XeGfx/epp.value` (varsayılan 16).

### Deneme #12 — 2026-12-24 (Şeffaf Terminal & Dock İkon Kök Nedeni + `rodgod-rr` Arrow Lake Testi + Liquid Glass 120 Hz Hızlandırma)
* **Şeffaf / Boş Terminal (`Terminal.app`) Kök Nedeni (ÇÖZÜLDÜ):**
  * macOS 26 Tahoe'da `Terminal.app` `libswiftMetal.dylib` bağlıyor ve `XeGfxAccel` aktifken metin alanını Metal üzerinden çiziyor. `/Library/GPUBundles/nvmtl-allow.txt` içinde `!Terminal` olmadığı için `NVMTLDriver` Metal vermeyi reddediyor ve Terminal'in içi tamamen şeffaf cam (boş) kalıyordu (`UEFIGraphicsFB`'de Metal aygıtı olmadığı için CPU'ya düşüp normal çiziyordu).
  * **Çözüm:** `nvmtl-allow.txt` içine `!Terminal` ve `!System Settings` eklendi (`lsof` ile `NVMTLDriver` + `libvulkan_intel.dylib` + `libnvmtl_translate.dylib` yüklenmesi doğrulandı, `0` hata).
* **Dock & Uygulama İkonlarında Doku Sızması Kök Nedeni (ÇÖZÜLDÜ):**
  * 20 Dock ikonunun `NSWorkspace` üzerinden PNG'ye çizdirilerek görsel doğrulanmasında, `!iconservicesagent` `nvmtl-allow.txt` içindeyken ardışık ikonların (`Safari → Messages → Maps → Photos`, `iPhone Mirroring → System Settings`, `Notes → Claude/UYAP`) piksellerinin birbirine sızdığı kanıtlandı.
  * Ayrıca `iconservicesagent` ve `iconservicesd` `SIGTERM` (`killall`) sinyalini yok saydığı için `killall -9` yapılmadan eski ikili ve bozuk `/private/var/folders/*/*/C/com.apple.iconservices*` önbelleği bellekte kalıyordu.
  * **Kalıcı Çözüm:** `nvmtl-allow.txt` kesin liste olarak **`!WindowServer`, `!Terminal`, `!System Settings`** (`!iconservicesagent` KAPALI!) şeklinde sabitlendi; [`scripts/ikon-duzelt-rebootsuz.sh`](../scripts/ikon-duzelt-rebootsuz.sh) ve [`gpu/kur-offline.sh`](../gpu/kur-offline.sh) `killall -9` + tam önbellek temizliğiyle güncellendi. Sonuç: **20/20 Dock ikonu %100 bozulmasız**, `0` `TextureIOError`, boşta `%0.0 CPU` (ek olarak 315 `.app`/`.appex` ikonu ön-yüklendi).
* **Upstream `rodgod-rr` Depoları Arrow Lake (`Core Ultra 9 285H` / `8086:7D51`) Test Raporu:**
  * **`rodgod-rr/XeGfx-intel-drivers v0.2.1-2`:** `XeGfx.kext` Arrow Lake `7D51`'de aşama 7'ye kadar (`mtl_guc_70.bin` 70.83.0, 3 motor `rcs0/bcs0/ccs0` OK) sorunsuz açıldı ve `NVMTLDriverXe.bundle` yüklendi; ancak `XeGfxIntelFB 0.15` `CoreDisplay`'e `GFX0-0x301-A: newUserClient failed: 0 0xe00002be` döndüğü için `WindowServer` her 10 sn'de bir `CoreDisplay::Assert` (`CGXMappedDisplayStart`, `SIGABRT`) çöküş döngüsüne girdi (Apple logosu %25'te takılı). Çalışan `WTLIntelGfx` + `XeGfxIntelFB 0.10.1` yığınına geri dönüldü.
  * **`rodgod-rr/IntelHybridCores v0.5.1`:** 6 P-çekirdek (`hw.perflevel0`) + 10 E/LP-E çekirdek (`hw.perflevel1`) tanındı ve `debug.hc_selftest` geçti; ancak 6–8 dk içinde yük/mod 4 altında iki kez birebir aynı çekirdek paniğini tetikledi: `Ticket lock ... is unexpectedly not owned by thread @lock_ticket.c:164` (`_thread_setrun + 0xc65`). SSD EFI'den kaldırıldı.
  * **NVRAM `xeintelfb-starts` Notu:** İki panik üst üste 120 sn dolmadan yaşanınca NVRAM `xeintelfb-starts=%02` oluyor ve `XeGfxIntelFB` açılmıyor (`AGDC acilamadi`). Kurtarma: `sudo nvram -d xeintelfb-starts` + yeniden başlatma.
* **Canlı A/B Performans Testleri ve Kalıcı Hızlandırma (Liquid Glass AÇIK — `reduceTransparency=0`, `2880×1800 @ 120.00 Hz`):**

  | Test / Profil | CPU Tek Çekirdek (`100M sqrt`) | CPU 16T (`1.6B sqrt`) | `CVDisplayLink` Pencere Sürükleme FPS | `mark_us` | `flip_us` |
  | :--- | :---: | :---: | :---: | :---: | :---: |
  | **Eski varsayılan** (`EPP=32`, `boost_us=1000`, `hold=1500 ms`, `latch=1`) | `475.0 ms` (`0.21 Gops/s`) | `319.7 ms` (`5.00 Gops/s`) | **67.5 FPS** | `5.01 ms` | `5 µs` |
  | **Yeni kalıcı ayar** (`EPP=16`, `boost_us=200`, `hold=5000 ms`, `latch=1`) | **`195.8 ms` (2.43× hızlı)** | **`255.6 ms` (`6.26 Gops/s`, +%25)** | **89.8 FPS (+%33)** | **`4.11 ms`** | **`4 µs`** |
  | Denenen `latch=0` (`EPP=16`, `boost_us=200`, `hold=5000 ms`) | `195.8 ms` | `255.6 ms` | `82.1 FPS` (daha yüksek `mark_us=6.22 ms`) | `6.22 ms` | `4 µs` |

  * `/Library/XeGfx/epp.value` → **`16`** (`0x10`), [`scripts/xegfx-autostart.sh`](../scripts/xegfx-autostart.sh) → `boost_us=200` / `boost_hold_ms=5000` kalıcı hale getirildi; Liquid Glass açık tutulurken pencere/Dock animasyon gecikmeleri kısaltıldı (`NSWindowResizeTime=0.001`, `expose-animation-duration=0.1`, `QLPanelAnimationDuration=0`).
