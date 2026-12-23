# Değişiklik geçmişi

Bu kurulumda yapılan her şey, sırasıyla. Her satırın ayrıntısı ilgili commit'te (`git log`) ve kılavuzlarda.
Kurulum iki yardımcıyla yapıldı: önce Gemini (Antigravity), sonra Claude (Claude Code).

## 1. OpenCore EFI'nin açılır hale gelmesi (`EFI/OC/config.plist` geçmişi)

`config.plist`'in yedeklerinden çıkarılan sıra. Depoda her biri ayrı commit (`git log -- EFI/OC/config.plist`).

| # | Değişiklik | Neden |
|---|---|---|
| 1 | Başlangıç config'i (MacBookPro16,2, VirtualSMC, VoodooI2C/PS2, AirportItlwm, AppleALC, SSDT'ler) | Temel kurulum |
| 2 | Yamalı `DSDT.aml` + özel `APIC.aml` (Local APIC girdileri) eklendi; firmware `DMAR` ve `APIC` tabloları silindi | Lenovo Core Ultra `EXITBS:START`'ta donuyordu; MADT yalnız x2APIC girdisi içeriyordu |
| 2 | `DevirtualiseMmio`, `ResizeAppleGpuBars`, `AppleXcpmForceBoost`, `LapicKernelPanic` kapatıldı; `DisableRtcChecksum` açıldı | Arrow Lake'te açılış hataları |
| 2 | `NullEthernet`, `SMCProcessor`, `SMCSuperIO`, `SMCLightSensor`, `YogaSMC`, `SSDT-Disable_Network_RP10` kapatıldı; `DebugEnhancer` eklendi | Panik ayıklama, uyumsuz kextler |
| 2 | Debug log açık (`Target=67`, `AppleDebug`, `SysReport`), `DmgLoading=Any`, boot-args `-v debug=0x100 ... -lilubetaall` | Ayıklama, Recovery açılışı |
| 3 | `SetApfsTrimTimeout` -1 → 0 | NVMe TRIM açılışı geciktiriyordu |
| 4 | `UEFIGraphicsFB.kext` eklendi, `WhateverGreen` kapatıldı, çözünürlük 1920x1080 | Arc 140T (7D51) desteklenmiyor; siyah ekran |
| 5 | iGPU'ya `AAPL,boot-display` + model; `ArrowLakeHI2C.kext` (touchpad); `AirportItlwm-Tahoe-BE200.kext` (Wi-Fi 7); VoodooPS2 fare/trackpad kapalı; `LauncherOption=Full`; `Timeout=2`; debug log kapalı; çözünürlük `Max`; boot-args `keepsyms=1 -vi2c-force-polling -igfxvesa -lilubetaall itlwm_he=1 amfi=0x80 ipc_control_port_options=0 xegfx.nvram_trace=0` | Siyah ekran çözümü, touchpad, Wi-Fi, GPU hızlandırma için AMFI, SSD'den açılış |

Bu son hal bugün kullanılan config'tir (sonraki `oncesi-touchpad`, `oncesi-xegfx` yedekleri aynıdır).

## 2. Scriptler ve kılavuz (Gemini / Antigravity, depodaki ilk 10 commit)

| Commit | Ne |
|---|---|
| `e5829b1` | Kurulum sonrası rehber + `1-ssd-efi-kur.sh` (USB'siz SSD açılışı) |
| `2e9da51` | `LauncherOption=Full` (Lenovo UEFI NVRAM kaydı) |
| `bf99afb` | `0-hepsi-duzelt.sh`: sessiz açılış, 2880x1800, uyku/UI ayarları |
| `a9546d5` | `5-grafik-kur.sh`: WTLIntelGfx/XeGfx kaynaktan derleme ve kurulum |
| `72f4114` | `DOCS/GUNLUK-VE-TEKNIK-NOTLAR.md`: tüm süreç, Recovery atlatma, BE200, bcdedit |
| `35108d1` | `6-touchpad-duzelt.sh` (Arrow Lake-H I2C) |
| `9e0e031` | `7-durum-tamir-rapor.sh` |
| `a436417`, `27f34a6`, `d9930b6` | SYNA2BA6 touchpad, UEFIGraphicsFB / XeGfxIntelFB çakışması, bootvram+VBL yamalı XeGfxIntelFB |

## 3. Denetim ve GPU hızlandırma (Claude, 2026-12-02)

| Ne | Nerede |
|---|---|
| Tam sistem denetimi (EFI, kextler, NVRAM, AuxKC, donanım) | [`2026-12-02-denetim-raporu.md`](2026-12-02-denetim-raporu.md) |
| XeGfx aşama 1–7 testi, WindowServer arming | `scripts/5-xegfx-test.sh`, `scripts/6-xegfx-arm.sh` |
| Metal plugin upstream `137618a` güncellemesi | `scripts/6a-plugin-guncelle.sh` |
| Zero-copy flip taşındı; tampon 8192; GuC TLB darboğazı (0 kare/sn) çözüldü; vblank beklemesi kaldırıldı | `gpu/patches/wtlintelgfx/0001–0004`, `scripts/6b-zcflip-kur.sh` |
| IntelFB VBL periyodu ölçüme göre uyarlanır (takılma) | `gpu/patches/xegfxintelfb/0001` |
| Açılışta otomatik GPU (LaunchDaemon, panik/döngü korumalı) | `scripts/xegfx-autostart.sh`, `scripts/xegfx-otomatik.sh` |
| 120 Hz (deneysel): VTOTAL ve VRR zamanlama üreteci | `gpu/patches/wtlintelgfx/0005–0006`, `scripts/xegfx-120hz.sh` |
| Kare/sn darboğazı: WindowServer'ın GPU beklemesi çekirdeğe ve ayrı iş parçacığına taşındı (deneysel) | `gpu/patches/wtlintelgfx/0007`, `scripts/xegfx-akicilik.sh` |
| Hazır derlenmiş sürücüler + internetsiz kurulum | `gpu/binaries`, `gpu/kur-offline.sh`, [`OFFLINE-KURULUM.md`](OFFLINE-KURULUM.md) |
| EFI depoya eklendi (SMBIOS silinmiş) | `EFI/` |

## 4. 60/120 Hz Akıcılık & 6 Darboğaz Çözüm Paketi (Antigravity, 2026-12-02)

| Ne | Nerede |
|---|---|
| Canlı özellik durum matrisi, 6 kök neden analizi ve deneme günlüğü | [`DURUM-RAPORU.md`](DURUM-RAPORU.md) |
| AGDC K5 BGRA (`0x10001`) + Apple ICL renk katmanları (`1/2/4`) — her karedeki ekstra CoreDisplay GPUPass'i kaldırır | `gpu/patches/wtlintelgfx/0008-local-agdc-k5-bgra-and-colour-stages.patch` |
| Yama `0007` senkron `nvSurfWaitReady` / `iopMapSurface` sıralama hatası düzeltmesi + 4-slot GGTT önbelleği + işçide hibrit vblank latch + `debug.nvaccel_iop_xe_stats` | `gpu/patches/wtlintelgfx/0009-local-zcflip-fastpath-ggtt-cache-latch-and-stats.patch` |
| Geciken karelerde SLPC GPU saat tabanını 800 MHz → 2350 MHz yükseltme (`xgGtMin`, `debug.xegfx_gt_min`, `debug.xegfx_gt_act`) | `gpu/patches/wtlintelgfx/0010-local-slpc-gt-clock-floor-boost.patch` |
| WindowServer için `VK_KHR_global_priority` (`HIGH`) Vulkan kuyruğu | `gpu/patches/wtlintelgfx/0011-local-plugin-ws-high-global-priority.patch` |
| `XeGfxIntelFB 0.10.1`: her GOP tabanında donanım imleci + ATNA40HQ01 için Pipe A canlı `2880×1800` `NVRMTiming` + uyarlanır VBL + isteğe bağlı `-xe120hz` doğal açılış 120 Hz | `gpu/patches/xegfxintelfb/0002-xifb-0.10-bootvram-hwcursor-pipetiming-vbl-120hz.patch` |
| Salt-okunur tam GPU/Hz/HW-cursor/AGDC/SLPC teşhis + tek komut derle/kur/test/geri-al | `scripts/xegfx-tam-teshis.sh`, `scripts/xegfx-performans-kur.sh`, `scripts/xegfx-autostart.sh` |

## 5. `IdeaPadEPP 1.1`, İkon/Terminal Düzeltmesi, `rodgod-rr` Testi ve Liquid Glass 120 Hz İyileştirmeleri (2026-12-19 – 2026-12-24)

| Ne | Nerede |
|---|---|
| `IdeaPadEPP 1.1`: Arrow Lake XCPM HWP 100 MHz birim hatası düzeltmesi (tek çekirdek 3.3 → 5.39 GHz, varsayılan `EPP=16`) | `cpu/IdeaPadEPP/`, `cpu/epp-kur.sh` |
| Şeffaf/boş Terminal (`!Terminal` eksikliği) ve Dock ikon bozulması (`!iconservicesagent` kapatma + `killall -9` + tam önbellek temizliği) kesin çözümü | `scripts/ikon-duzelt-rebootsuz.sh`, `gpu/kur-offline.sh` |
| Liquid Glass açıkken 120 Hz akıcılık ayarı (`boost_us=200`, `boost_hold_ms=5000`, `EPP=16`: 67.5 → 89.8 FPS, ST CPU 2.43× hızlı) | `scripts/xegfx-autostart.sh`, `cpu/epp-kur.sh` |
| `rodgod-rr/XeGfx-intel-drivers v0.2.1-2` ve `IntelHybridCores v0.5.1` Arrow Lake (`8086:7D51` / `285H`) uyumluluk test bulguları ve NVRAM `xeintelfb-starts` kurtarma notu | [`CHANGELOG.md`](../CHANGELOG.md), [`DURUM-RAPORU.md`](DURUM-RAPORU.md) |

Ayrıntılar ve kronolojik sorun/çözüm tablosu: [`GPU-HIZLANDIRMA.md`](GPU-HIZLANDIRMA.md) · Canlı durum: [`DURUM-RAPORU.md`](DURUM-RAPORU.md) · Sürüm günlüğü: [`CHANGELOG.md`](../CHANGELOG.md).
