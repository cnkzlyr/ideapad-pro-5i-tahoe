# 🤖 Antigravity CLI Devir Teslim Belgesi (Handoff) — `ideapad-pro-5i-tahoe`

> **Amaç:** Bu belge, uzak bulut ortamında yürütülen tüm teşhis, mühendislik ve yama geliştirme sürecini **laptopun üzerinde çalışacak yerel Antigravity CLI ajanına** eksiksiz devretmek için hazırlanmıştır.

---

## 1. Donanım & Sistem Özeti
* **Cihaz:** Lenovo IdeaPad Pro 5i (16" / Arrow Lake-H)
* **CPU:** Intel Core Ultra 9 285H (16 çekirdek)
* **iGPU:** Intel Arc 140T (`8086:7D51`, rev `0x03`, Xe-LPG+, RPn=800 MHz, RP1=800 MHz, RP0=2350 MHz)
* **Panel:** Samsung `ATNA40HQ01-0` 2880×1800 OLED 120 Hz (base EDID DTD **yok**; VRR `VTOTAL=3840` @ 60 Hz / `VTOTAL=1920` @ 120 Hz)
* **Touchpad:** `SYNA2BA6` (`0x06CB:0xCF00`) — Arrow Lake-H I2C (`8086:7778-777B`, `7750-7751`) + `ArrowLakeHI2C.kext` + `-vi2c-force-polling` + `i2c-touchpad-enable`
* **Wi-Fi / BT:** Intel BE200 (`8086:272B`) + `AirportItlwm-Tahoe-BE200.kext` (`itlwm_he=1`) / `8087:0036`
* **Ses:** Intel Arrow Lake-H Audio (`8086:7728`, PCI class `0x040100` SST/SOF DSP modu) — **henüz çalışmıyor** (USB/BT ses çalışıyor)
* **OS:** macOS 26 Tahoe (`26.7.3`, build `25G342`)
* **Repo:** `https://github.com/cnkzlyr/ideapad-pro-5i-tahoe` (yerel yol: `~/tahoe-perf`)

---

## 2. Şu Ana Kadar Yapılanlar ve Canlı Ölçümler

### A) Başlangıç Durumu (`tam-teshis-20261202-175708.txt`)
* Pencere sürükleme: **12.7 FPS** (`WindowServer` CPU `%70–77`)
* Donanım imleci: **KAPALI** (`CUR_CTL_A=0`)
* `NVRMTiming`: **YOK** (AGDC yanlış `2560×1600 @ 165 Hz` Legion zamanlamasını kullanıyordu)
* GPU saati: `800 MHz` (SLPC kilidi)

### B) Faz 1 (`2330bc9`, `07a51da`, `695e76a`) — Tamamı Doğrulandı (`tam-teshis-20261202-184844.txt`)
* **Yamalar `0008`–`0011` + `XeGfxIntelFB 0.10.1`:**
  * `0008`: `XeGfxAGDC` K5 BGRA (`0x10001`) + renk katmanları (`1/2/4`).
  * `0009`: `performTransaction` içindeki senkron `nvSurfWaitReady` + `20.7 MB` `iopMapSurface` sıralama hatası düzeltildi; 4 yuvalı GGTT önbelleği (`%99.91` isabet, `flip_us=5–7 µs`); hibrit vblank latch; timeline stats.
  * `0010`: `XeGfx.kext` SLPC `xgGtMin` / `debug.xegfx_gt_min` (`2350 MHz` canlı boost).
  * `0011`: `WindowServer` Vulkan kuyruğuna `VK_QUEUE_GLOBAL_PRIORITY_HIGH_KHR`.
  * `0002-xifb`: `128×128 ARGB` donanım imleci @ GGTT `0xFFFE0000` (GOP `0xFEC00000..0xFFFC7000` üstünde), Pipe A `NVRMTiming`, uyarlanır VBL, `-xe120hz` boot desteği.
* **Sonuç:** **12.7 FPS → 25.0 FPS (60 Hz) → 42.3 FPS (120.01 Hz VRR)**.

### C) Faz 2 v1 (`8556297`) — Laptopta Şu An Kurulu Olan Durum (`tam-teshis-20261202-192017.txt`, `profil-cpu-20261202-192943.txt`)
* **Çalışanlar:**
  * `-xe120hz` açılıştan itibaren **120.02 Hz** (`SPDisplaysDataType`: `2880 x 1800 @ 120.00Hz`, `VBL = 8331 µs`).
  * `0012` (`selector 13` numaralı CB mark'ları): `marks=7470, seq_marks=7470`, 100 ms zaman aşımı **`14 → 1`** düştü.
  * SLPC canlı GPU saati **`2350 MHz`**.
  * `Thread_14913` (`vkWaitForFences`) yalnızca `%9` CPU — **Tile4+CCS ile GPU çizimi zaten ~3 ms'ye indi**.
* **Ortaya Çıkan Hata (Neden şu an 21–29 FPS ve fare/görüntü atlıyor?):**
  * `profil-cpu-20261202-192943.txt` stack sample'ında `ws_main_thread` içindeki `CARenderOGLRenderDisplayWithOptions` süresinin **%41'inin (81/197 örnek)** tek bir çağrıda kilitlendiği görüldü:
    `-[NVMTLRenderCommandEncoder setFragmentTexture:atIndex:] -> nvmtl_surface_in_for_cb`
  * Nedeni: `0013` v1'deki `w >= 256` eşiği Finder/Terminal/Safari pencerelerine de `_optShadow` verdi ve `nvmtlSurfaceOutInline` içindeki `IOSurfaceLock(0)/Unlock` seed'i artırıp `nvmtl_surface_pending_write()` eşleşmesini bozdu → her karede 20.7 MB senkron upload.

### D) Faz 2 v2 (`25011a9`, `e9279fa`) — GitHub'da HAZIR, Laptopta Kurulum Bekliyor!
* **Yama `0014` (`gpu/patches/wtlintelgfx/0014-local-opt-shadow-fullscreen-inline-upload-and-scanline-latch.patch`):**
  1. `_optShadow` yalnızca tam ekran kompozitör hedeflerine (`w >= 2560 && h >= 1600`).
  2. `nvmtl_surface_in_for_cb` kilit-siz 3 ns hızlı yol + satır içi `nvmtl_vk_cmd_opt_upload`.
  3. `nvmtlSurfaceOutInline` içindeki seed artırımı kaldırıldı.
  4. `nvXeZcLatched` `PIPE_DSL` tarama satırı takibiyle 250 satır kala `IODelay(25)` (<25 µs hassasiyet).
  5. `NVMTLDriver` `-O2` ile derlenir (`scripts/xegfx-performans-kur.sh`).
  6. `scripts/xegfx-profil.sh` sürükleme sırasında canlı `CUR_CTL_A`/`CUR_POS_A` örnekler.

---

## 3. Yerel Ajanın İlk Yapacağı İşler (Sırayla)

1. **Yama `0014`'ü kur ve yeniden başlat:**
   ```sh
   cd ~/tahoe-perf && git pull && sudo bash scripts/hepsini-kur-ve-dene.sh kur && sudo reboot
   ```
2. **Yeniden açılınca canlı profil + teşhis al:**
   ```sh
   cd ~/tahoe-perf && sudo bash scripts/hepsini-kur-ve-dene.sh test
   ```
3. **Çıktıyı yorumla:**
   * Hedef: `ws_main_thread` CPU `< %30`, sürükleme FPS **`80–120 FPS`**, `HW Cur` = `0x00004022@...` (sıfır değil!).
   * Eğer `CUR_CTL_A` hâlâ `0x00000000` ise `XeGfxIntelFB` `setCursorImage`/`curRegs` loglarını kontrol et.
   * Eğer `ws_main_thread` hâlâ yüksekse `sample WindowServer 3` ile yeni sıcak noktayı bul.
4. **Kalan Eksikler:**
   * **Ses (`8086:7728`):** PCI class `0x040100` (SST/SOF DSP). `SimpleHDA.kext` yalnızca `0x040300` (HDA) destekler; BIOS'ta HDA/DSP anahtarı yoksa AppleALC/SimpleHDA çalışmaz — önce `ioreg -l | grep -i -A15 "7728"` ile gerçek `class-code` ve codec varlığını doğrula.
   * **OLED Parlaklık:** `ATNA40HQ01` DPCD AUX parlaklığı (`0x720`/`0x722`) `XeGfxIntelFB` içine bağlanabilir.
5. **Acil Geri Alma:**
   * `sudo bash scripts/xegfx-performans-kur.sh geri && sudo reboot`
   * Veya `opt-shadow` kapatma: `sudo touch /Library/GPUBundles/.xemtl-no-opt-shadow`

---

## 4. Kural
Yapılan her değişikliği, çalışan/çalışmayan özellikleri ve ölçümleri Türkçe olarak `DOCS/DURUM-RAPORU.md` dosyasına ekleyip GitHub'a (`main`) commit & push et.
