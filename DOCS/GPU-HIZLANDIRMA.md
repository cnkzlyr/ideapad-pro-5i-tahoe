# Intel Arc (8086:7D51) GPU hızlandırma — Lenovo IdeaPad Pro 5i (Core Ultra 9 285H)

Bu belge, macOS 26 Tahoe'da Arrow Lake-H iGPU'sunun (Xe-LPG+, `8086:7D51`) Metal ile çalıştırılmasını,
yaşanan sorunları ve çözümlerini anlatır. Sürücü yığını:
[WTLIntelGfx / XeGfx](https://github.com/watchthelight-labs/WTLIntelGfx) 0.0.48 (`137618a`) + bu depodaki yerel yamalar.

## Bileşenler

| Bileşen | Yer | Görev |
|---|---|---|
| `XeGfx.kext` | `/Library/Extensions` | Linux i915 sürücüsü (FreeBSD drm-kmod/LinuxKPI üzerinden XNU'da), GuC, motorlar |
| `XeGfxAccel.kext` | `/Library/Extensions` | macOS hızlandırıcısı (NMXAccel), WindowServer'ın ekran aktarımı (display pipe) |
| `XeGfxAGDC.kext` | `/Library/Extensions` | AGDC / ekran kimliği köprüsü |
| `XeGfxIntelFB.kext` | `/Library/Extensions` | Framebuffer (0.9.7 + samwu07 bootvram/VBL yaması + yerel uyarlanır VBL) |
| `NVMTLDriver.bundle` | `/Library/GPUBundles` | Metal plugin (Metal → Vulkan çevirisi) |
| `nvmtl/` | `/Library/GPUBundles` | Mesa ANV (`libvulkan_intel.dylib`), libdrm |
| `nvmtl-allow.txt` | `/Library/GPUBundles` | Metal'i hangi süreçlerin kullanacağı (`!` = sadece GPU devreye alınınca) |

Hazır derlenmiş halleri: [`gpu/binaries/`](../gpu/binaries). Kurulum (internetsiz): [`gpu/kur-offline.sh`](../gpu/kur-offline.sh).

## Açılışta nasıl devreye girer

XeGfx tasarım gereği açılışta kendiliğinden yüklenmez. Sırası:

1. `kmutil load -b org.watchthelight.XeGfx`
2. `sysctl debug.xegfx_stage=1..7` (4 = i915 + GuC init, 7 = GPU'yu XeGfxAccel'e devret).
   Sonuçlar `ioreg -c XeGfxResident` içinde (`XeGfxGt`, `XeGfxExec`).
3. Arming: `debug.xegfx_agdc=1`, `debug.xegfx_agdc_k5=1`, `debug.nvaccelfb=1 → 3`, `debug.nvaccel_iop=1`;
   `debug.nvaccel_heads_piped` 0 değilse ekran yolu hazırdır.
4. Zero-copy flip: `debug.nvaccel_iop_zcflip=1`, `debug.nvaccel_iop_zc_nowait=1`.
5. WindowServer yeniden başlatılır → masaüstü GPU'da birleştirilir (composite).

Bunu açılışta otomatik yapan servis: `org.local.xegfx-autostart` (LaunchDaemon) →
[`scripts/xegfx-autostart.sh`](../scripts/xegfx-autostart.sh). Giriş ekranında ~1 dk sonra ekran bir kez 2-3 sn kararır;
girişi bundan sonra yapın.

Koruma:
- Aşamalar sırasında bir işaret dosyası tutulur. Mac bu sırada panik yapıp yeniden açılırsa, sonraki açılışta servis
  **kendini kapatır** (açılış döngüsü olmaz).
- Son başarılı başlatmadan sonra bir kernel panik raporu varsa yine kapanır.
- WindowServer 90 sn içinde 2'den fazla çökerse flip kapanır, WindowServer yazılımsal moda alınır.
- Kayıt: `/Library/XeGfx/autostart.log`. Yeniden açmak: `sudo rm /Library/XeGfx/autostart.disabled`.

Elle tek komut: `sudo bash scripts/xegfx-hepsi.sh flip`.

## Çözülen sorunlar (kronolojik)

| # | Sorun | Neden | Çözüm |
|---|---|---|---|
| 1 | Swift Metal testi 0 aygıt gösteriyordu | `nvmtl-allow.txt` listesinde olmayan süreç Metal göremez | Test `mtlprobe` ile yapılır; sorun değil |
| 2 | WindowServer GPU'yu görmüyordu | Arming yapılmamıştı | [`scripts/6-xegfx-arm.sh`](../scripts/6-xegfx-arm.sh) |
| 3 | Metal plugin'de doku bariyeri hatası | Upstream 137618a düzeltmesi | [`scripts/6a-plugin-guncelle.sh`](../scripts/6a-plugin-guncelle.sh) |
| 4 | Her kare CPU ile kopyalanıyordu (takılma) | Kopyalama yolu | Zero-copy flip (upstream `3166b67`, ArrowWhatever 0008/0009) elle taşındı → yama 0001 |
| 5 | Flip her kareyi reddediyordu (`zc_fail`) | 2880×1800 kare = 5063 sayfa, tampon 4224 | Tampon 8192 → yama 0002 |
| 6 | Flip açıkken 0 kare/sn | Her flip'te sayfa başına GuC TLB geçersizleme (5063 istek) ve uyuma | PTE'ler doğrudan yazılıp tek GGTT flush → yama 0003 |
| 7 | ~30 kare/sn tavan | Flip içinde bir sonraki vblank bekleniyordu | `debug.nvaccel_iop_zc_nowait` → yama 0004 |
| 8 | Ekran 58.5/60 Hz | GOP panelin 120 Hz zamanlamasını VTOTAL=3840 (2×1920) ile sürüyor | Bkz. aşağıdaki 120 Hz bölümü → yama 0005, 0006 |
| 9 | 120 Hz açık olsa da akıcı değil, ~25–35 kare/sn | WindowServer her karede GPU'nun bitmesini kendisi bekliyor (`waitUntilCompleted`); plugin'in "kare bitti" işaretleri yalnız NVK (NVIDIA) yolunda vardı | İşaretler Intel'de XGDR istemcisinin 1. seçicisiyle çekirdeğe gider; ekran çevirme ayrı iş parçacığında, GPU bitince yapılır → yama 0007, [`xegfx-akicilik.sh`](../scripts/xegfx-akicilik.sh) (deneysel, onaylı test) |

Teşhis araçları: [`xegfx-ab.sh`](../scripts/xegfx-ab.sh) (flip açık/kapalı kare/sn), [`xegfx-ab2.sh`](../scripts/xegfx-ab2.sh)
(bekleme açık/kapalı), [`xegfx-flip-teshis.sh`](../scripts/xegfx-flip-teshis.sh) (spindump ile WindowServer yığını),
[`xegfx-hz-teshis.sh`](../scripts/xegfx-hz-teshis.sh) (zamanlama/VRR registerları + gerçek yenileme ölçümü).

Kayıt okuma (salt-okunur, sürücüdeki hazır sysctl'ler):
```sh
sudo sysctl -w debug.nvaccel_mmio_addr=393216     # 0x60000 TRANS_A zamanlamalari
sysctl -x debug.nvaccel_mmio_win                    # 64 dword
sudo sysctl -w debug.nvaccel_dpcd_addr=256          # DPCD 0x100
sysctl -x debug.nvaccel_dpcd
```

## 120 Hz (deneysel)

Panel: Samsung ATNA40HQ01 OLED, EDID'de detaylı zamanlama yok, FreeSync aralığı 30–120 Hz, DPCD
`MSA_TIMING_PAR_IGNORED` destekli. Canlı registerlar:

| | Değer |
|---|---|
| Çözünürlük | 2880×1800, HTOTAL 3080 |
| VTOTAL | 3840 (= 2 × 1920) |
| Link | 5.4 Gbps × 4 hat, piksel saati 709.6 MHz |
| `TRANS_VRR_CTL` (0x60420) | 0xa00007f8 — VRR zamanlama üreteci açık, guardband 2040 |
| `VRR_VMIN/VMAX/FLIPLINE` | 3839 (sabit 60 Hz) |
| `TRANS_PUSH` (0x60a70) | 0x80000000 |

Yani GOP paneli zaten 120 Hz zamanlamasında, dikey boşluğu iki katına çıkararak 60 Hz'de sürüyor. 1920 satır = tam 120.00 Hz.
Sadece `TRANS_VTOTAL` yazmak işe yaramadı (ölçüm 60.4 Hz): Meteor/Arrow Lake'te kare uzunluğunu VRR üreteci belirliyor.
Yama 0006 guardband'i (v − 1800), `VMIN/VMAX/FLIPLINE`'ı (v − 1) yazar ve `TRANS_PUSH` gönderir.

```sh
sudo bash scripts/xegfx-120hz.sh        # kurulum (1 yeniden başlatma), sonra tekrar: 20 sn onaylı test
sudo bash scripts/xegfx-120hz.sh geri   # 60 Hz, otomatik 120 Hz kapalı
```
Onay verilmezse 20 sn sonra kendiliğinden 60 Hz'e döner. Onaylanırsa `/Library/XeGfx/hz120` oluşur ve açılış servisi uygular.

Daha kapsamlı yol (i915'in eDP'yi tamamen devralması, 240 Hz, parlaklık):
[Mountainatic/ArrowWhatever](https://github.com/Mountainatic/ArrowWhatever) yamaları 0010–0037 (ARL-HX, XeGfx 0.0.44 tabanlı;
taşınmadı).

## Kare hızı araştırması ve 60/120 Hz Akıcılık Paketi (2026-12-02)

Önceki ölçümler (pencere sürüklenirken, `xegfx-gpu-teshis.sh`):

| Mod | Kare/sn |
|---|---|
| Eski mod, 60 Hz | 28–30 |
| Yama 0007 (hatalı sıralama), 60 Hz | 29–35 |
| Yama 0007 (hatalı sıralama), 120 Hz | 30–36 |

Kaynak kod denetiminde ~30 kare/sn tavanının **6 somut kök nedeni** tespit edilip yamalandı (ayrıntı: [`DURUM-RAPORU.md`](DURUM-RAPORU.md)):

1. **Yama `0007` sıralama hatası (Yama `0009` ile düzeltildi):** `performTransaction()` içinde `nvXeAsyncStart` satır 1854'te, ama senkron `nvSurfWaitReady()` satır 1827'de ve 20.7 MB `iopMapSurface()` satır 1836'daydı — WindowServer her karede hâlâ GPU'yu bekliyordu! Artık Intel zero-copy hızlı yolu en başta çalışır (<5 µs).
2. **GGTT 10.126 MMIO PTE/kare yükü (Yama `0009`):** 4 yuvalı GGTT önbelleği (`debug.nvaccel_iop_zc_cache=1`) eklendi; %99.9+ karede tek `PLANE_SURF` yazımı (~2 µs).
3. **Asenkron işçide vblank latch eksikliği (Yama `0009`):** `debug.nvaccel_iop_xe_async_latch=1` ile işçi `signalTransactionInterrupt` göndermeden önce hibrit uykuyla `PLANE_SURFLIVE` bekler (yırtılma ve çift tampon çakışmasını önler) ve `debug.nvaccel_iop_xe_stats` üzerinden mikrosaniye dökümü verir.
4. **Samsung ATNA40HQ01 boş EDID DTD + AGDC K5 eksik BGRA/renk katmanı (Yama `0008` + `XeGfxIntelFB 0.10.1`):**
   - `XeGfxIntelFB 0.9.7` EDID DTD bulamadığı için `NVRMTiming` yazmıyor, `XeGfxAGDC` de CoreDisplay'e yanlış **`2560×1600 @ 165 Hz`** ve BGRA'sız `0x80004` bildiriyordu → CoreDisplay her karede fazladan tam ekran `GPUPass` çalıştırıyordu!
   - `XeGfxIntelFB 0.10.1` (`gpu/patches/xegfxintelfb/0002`) canlı Pipe A registerlarından gerçek **`2880×1800`** `NVRMTiming` üretir, `0.10` donanım imlecini (her GOP tabanında!) açar ve `-xe120hz` boot-arg ile açılıştan doğal **120.00 Hz** raporlar.
   - `XeGfxAGDC` (Yama `0008`) BGRA (`0x10001`) + Apple ICL renk katmanlarını (`1/2/4`) bildirir (`debug.xegfx_agdc_k5_bgra=1`, `debug.xegfx_agdc_k5_colour=1`).
5. **GPU saatinin 800 MHz'te (RP1) takılması (Yama `0010`):** `XeGfx.kext` (`xgGtMin`, `debug.xegfx_gt_min`, `debug.xegfx_gt_act`) + `XeGfxAccel` geciken karelerde (`>= 3000 µs`) SLPC tabanını 2350 MHz'e çıkarıp 200 ms tutar.
6. **WindowServer Vulkan kuyruk önceliği (Yama `0011`):** `NVMTLDriver` içinde `VK_KHR_global_priority` (`VK_QUEUE_GLOBAL_PRIORITY_HIGH_KHR`).

Kurulum ve doğrulama (tek komut, yedekli, geri alınabilir):
```sh
sudo bash scripts/xegfx-tam-teshis.sh          # önce mevcut durumun tam verisi (reboot yok)
sudo bash scripts/xegfx-performans-kur.sh      # 0001-0011 + IntelFB 0.10.1 derle & güvenli kur
# yeniden başlatın, ardından:
sudo bash scripts/xegfx-performans-kur.sh test # 60/120 Hz FPS + GGTT cache + timeline doğrulama
sudo bash scripts/xegfx-performans-kur.sh geri # sorun olursa tek komutla eski sürücülere dön
```
Açılıştan itibaren macOS'un doğal **120.00 Hz** görmesi için (isteğe bağlı, SSD EFI'ye `-xe120hz` ekler):
```sh
sudo bash scripts/xegfx-performans-kur.sh 120hz-ac
```

## Bilinen sınırlar

- Ses: HDA denetleyicisi SOF/DSP modunda (class 0x040100); macOS'ta sürücüsü yok. USB/Bluetooth ses kullanın.
- Parlaklık: OLED, DPCD AUX ile; henüz bağlanmadı.
- `gpu/binaries/` içindeki çevrimdışı ön-derlenmiş ikililer donanım doğrulaması tamamlandıktan sonra güncellenecektir; yeni yamaları denemek için `scripts/xegfx-performans-kur.sh` kullanın.
- 02:39'da bir kez kernel paniği görüldü (stage 7'den ~15 dk sonra, `machine_switch_context`). Tekrarlanırsa servis kendini kapatır.

## Lisanslar

WTLIntelGfx BSD-2 (bkz. [`gpu/licenses`](../gpu/licenses)); zero-copy flip kodu ArrowWhatever 0008/0009'dan türetilmiştir
(PolyForm Noncommercial 1.0.0). Mesa MIT, LLVM Apache-2.0 + LLVM istisnası, NVIDIA open-gpu-kernel-modules MIT/GPL.
Bu depodaki ikililer yalnızca kişisel, ticari olmayan kullanım içindir.
