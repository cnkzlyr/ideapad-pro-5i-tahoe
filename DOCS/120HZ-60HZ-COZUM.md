# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / `8086:7D51`) — 120 Hz & 60 Hz Akıcılık / Atlama Çözüm Kılavuzu

Bu belge, Samsung `ATNA40HQ01` (2880×1800 120 Hz OLED) panelinde `PIPE_FRMCOUNT_A = 120.3 Hz` ve donanım imleci `CUR_POS_A = 130 Hz` ölçüldüğü halde günlük kullanımda neden **60 Hz bile hissedilmediği / atlama yaşandığı** sorununun 4 kök nedenini ve uygulanabilir çözümlerini özetler.

---

## Kök Nedenler ve Somut Çözümler

### 1. `-xe120hz` ↔ VRR `VTOTAL=1920` Tempo Uyumsuzluğu (Beat / Judder)
- Açılışta `XeGfxIntelFB 0.10.1` `boot-args` içinde `-xe120hz` olmadan başlatıldığında `CoreDisplay` / `WindowServer` zamanlamayı **`58.48 Hz` (`17.10 ms`)** üzerinden kilitler.
- Sonradan VRR registerları `VTOTAL=1920` (**`120.00 Hz`**) olarak değiştirildiğinde `WindowServer` hâlâ `58.48 Hz` ritminde kare gönderir; bu `58.5 ↔ 120` ritim farkı düzensiz kare atlaması (**judder**) oluşturur ve gözle **30–40 Hz gibi** görünür.
- **Çözüm:**
  - **Gerçek 120 Hz için:** SSD EFI `boot-args` içine **`-xe120hz`** ekleyin (`sudo bash scripts/xegfx-performans-kur.sh 120hz-ac`) ve açılışta hem `CoreDisplay` hem VRR aynı **`120.00 Hz`** saatinde çalışsın.
  - **Sorunsuz sabit 60 Hz için:** `sudo bash scripts/xegfx-120hz-akicilik-fix.sh 60hz-kilit` ile beat/judder tamamen kaldırılır.

### 2. Fiziksel Touchpad (`SYNA2BA6`) Polling Sınırı (`-vi2c-force-polling`)
- Deneme #9 ölçümlerinde yazılım `CGEvent(mouseMoved)` ile donanım imleci `CUR_POS_A = 130.0 Hz (p50 = 6.99 ms)` akıcı hareket ederken fiziksel touchpad'in atlaması, GPU'nun değil **giriş (HID) olay frekansının** darboğazda olduğunu gösterdi.
- `boot-args` içindeki `-vi2c-force-polling`, `VoodooI2C` / `ArrowLakeHI2C` sürücüsünü donanım GPIO kesmesi yerine yazılım zamanlayıcısına (polling) zorlar; `XeGfx` yoğunlaşırken polling gecikip imleci atlatır.
- **Ölçüm & Doğrulama:**
  ```bash
  sudo bash scripts/xegfx-120hz-akicilik-fix.sh olcum
  ```
  Bu komut 5 saniye boyunca touchpad'i / harici fareyi hareket ettirdiğinizde gerçek **HID olay Hz'sini**, `p50`/`p95` ms aralığını, **WindowServer flip FPS** değerini ve **`PIPE_FRMCOUNT_A` Hz** değerini yan yana raporlar:
  - Harici USB farede `125+ Hz` (akıcı), touchpad'de `30–60 Hz` çıkıyorsa sorun kesin olarak `-vi2c-force-polling`tir → `SSDT-GPI0.aml` içindeki Arrow Lake GPIO pin numarası doğrulanıp `-vi2c-force-polling` kaldırılmalıdır.

### 3. macOS 26 Tahoe Liquid Glass Bulanıklaştırma (Backdrop Blur) Yükü
- 2880×1800 çözünürlükte Tahoe'nun tam ekran Liquid Glass yarı-saydamlık ve Gaussian blur geçişleri `NVMTLDriver → Mesa ANV` köprüsünde her karede ek render geçişleri üretir; `8.33 ms` (120 Hz) hatta `16.67 ms` (60 Hz) bütçesini aşar.
- **Anında Çözüm (Reboot gerekmez):**
  ```bash
  sudo bash scripts/xegfx-120hz-akicilik-fix.sh uygula
  ```
  - `com.apple.universalaccess reduceTransparency = true` (şeffaflık/blur yükünü kapatarak ANV fragment yükünü ~%50–65 düşürür; animasyonlar akıcı kalır),
  - `XeGfx` akıcılık sysctl'lerini (`zc_cache=1`, `xe_async_latch=1`, `xegfx_gt_min=2350`, `k5_bgra=1`, `k5_colour=1`) ve güvenli `nvmtl-allow.txt` listesini doğrular.

### 4. Upstream `Mountainatic/ArrowWhatever` Yamaları `0035`–`0037` (Donanım Renk LUT/CTM)
- `ArrowWhatever` projesindeki yeni **`0035`–`0037`** yamaları (2026-11 sonrası):
  - **`0035` (`XeGfx.kext` — `xgPipeColour`):** `WindowServer` ekran renk profili (`DEGAMMA_LUT`, `3×4 CTM`, `GAMMA_LUT`, Night Shift) hesaplamasını GPU shader yerine doğrudan Intel Pipe A donanım registerlarına taşır → her 2880×1800 karede bir tam ekran shader geçişini siler.
  - **`0036` (`XeGfxAccel.kext`):** `xgPipeColour` entegrasyonu + geç kalan karelerde SLPC frekans tabanı (`iop_xe_boost_us`, `iop_xe_boost_hold_ms=150`) + `selector 13` numaralı surface mark (`200 ms` üst sınır).
  - **`0037` (`XeMTLDriver`):** `selector 13` numaralı CB mark serbest bırakma + 30 ms üstü geciken kare telemetrisi (`ws late`).
  - `0033` (Mesa ANV push) + `0035–0037` birlikte Arrow Lake üzerinde **126 FPS sabit / 93 FPS Genie Effect** olarak doğrulanmıştır.

---

## Hızlı Kullanım

```bash
# 1. Canlı ölçüm: HID (touchpad/fare) Hz + Panel Hz + WindowServer Flip FPS
sudo bash scripts/xegfx-120hz-akicilik-fix.sh olcum

# 2. Akıcılık optimizasyonlarını anında uygula (Liquid Glass blur kapalı + XeGfx sysctl)
sudo bash scripts/xegfx-120hz-akicilik-fix.sh uygula

# 3. İstersen judder'sız sabit 60 Hz moda kilitle
sudo bash scripts/xegfx-120hz-akicilik-fix.sh 60hz-kilit

# 4. Değişiklikleri geri al
sudo bash scripts/xegfx-120hz-akicilik-fix.sh geri
```
