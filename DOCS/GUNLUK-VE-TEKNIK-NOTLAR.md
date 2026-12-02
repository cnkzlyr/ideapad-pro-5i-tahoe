# Teknik Günlük ve Çözülen Sorunlar (Lenovo IdeaPad Pro 5i — 285H / macOS 26 Tahoe)

Bu belge; kurulumun başlangıcındaki `[EB|LOG:EXITBS:START]` kilitlenmesinden, USB'siz SSD açılışına, Intel Wi-Fi 7 BE200 sürücüsüne ve Intel Arc (`8086:7D51`) Metal hızlandırma mimarisine kadar tüm süreci ve teknik ayarları kaydeder.

---

## 1. Doğrulanmış Donanım & PCI Kimlikleri (`SysReport`)

* **Model:** Lenovo IdeaPad Pro 5i (Arrow Lake-H)
* **CPU:** Intel Core Ultra 9 285H
* **iGPU:** Intel Arc Graphics (`0x8086:0x7D51`, rev `0x03`, `PciRoot(0x0)/Pci(0x2,0x0)`) — *Harici Nvidia dGPU yok*
* **GOP Panel:** `2880x1800` (9 GOP modu: `2880x1800:1`, `1920x1080:1`, vb., GOP FB `0x70800000[0x13C6800]`)
* **Wi-Fi 7:** Intel BE200 (`0x8086:0x272B`, rev `0x1A`, Subsystem `0x8086:0x00F4`, `PciRoot(0x0)/Pci(0x6,0x0)/Pci(0x0,0x0)`)
* **NVMe SSD:** `0x1CC4:0x5414` (`PciRoot(0x0)/Pci(0x6,0x2)/Pci(0x0,0x0)`)
* **Ses:** Arrow Lake-H Audio (`0x8086:0x7728`, `PciRoot(0x0)/Pci(0x1F,0x3)`, `layout-id = 21`)

---

## 2. Kurulum Aşaması: `[EB|LOG:EXITBS:START]` Kilidinin Çözümü

Başlangıçta USB hazırlığı sırasında OpenCore tam `#[EB|LOG:EXITBS:START]` satırında takılıyordu.

### Sorunu Çözen Kritik EFI Müdahaleleri (Claude + USB EFI Düzenlemeleri)
1. **BIOS Ayarları:**
   * `Secure Boot`: **Disabled**
   * `Intel VMD / RST`: **Disabled** (AHCI)
2. **OpenCore 1.0.8 DEBUG + `SysReport`:**
   * Laptopun kendi OEM `APIC` (MADT) ve `DSDT` tabloları çekilip yamalandı.
3. **ACPI Tabloları (`ACPI -> Delete` & `Add`):**
   * Firmware `DMAR` tablosu düşürüldü (`TableSignature: DMAR`, `All: true`) — Core Ultra işlemcilerde çekirdek devir teslimi kilitlenmesini çözer.
   * Firmware `APIC` (MADT) tablosu düşürülüp (`TableSignature: APIC`, `All: true`), yerine **`x2APIC-only` özel `APIC.aml` (210 bayt)** eklendi (Lenovo Core Ultra'da boot CPU APIC ID uyumsuzluğunu çözen anahtar parça).
   * Yamalanmış `DSDT.aml` + rename yamaları (`GPI0 _STA -> XSTA`, `PNLF -> XNLF`, `_OSI -> XOSI`) + `SSDT-PLUG-ALT.aml`, `SSDT-EC.aml`, `SSDT-USBX.aml`, `SSDT-XOSI.aml`, `SSDT-GPI0.aml`, `SSDT-PNLF.aml`, `SSDT-ALS0.aml`, `SSDT-MCHC.aml`, `SSDT-RMNE.aml`, `SSDT-RTCAWAC.aml`, `SSDT-SBUS.aml` yüklendi (`SSDT-Disable_Network_RP10.aml` kapalı tutuldu).
4. **Çalışan `Booter -> Quirks` Kombinasyonu:**
   * `AvoidRuntimeDefrag = true`
   * `EnableSafeModeSlide = true`
   * `FixupAppleEfiImages = true`
   * `ProvideCustomSlide = true`
   * `RebuildAppleMemoryMap = true`
   * `SetupVirtualMap = true`
   * `SyncRuntimePermissions = true`
   * `ResizeAppleGpuBars = 0`
   * `AllowRelocationBlock = false`, `DevirtualiseMmio = false`, `EnableWriteUnprotector = false`, `ProtectUefiServices = false`
5. **Çalışan `Kernel -> Quirks` & `Emulate`:**
   * `AppleXcpmCfgLock = true`, `CustomSMBIOSGuid = true`, `DisableIoMapper = true`, `DisableLinkeditJettison = true`, `DisableRtcChecksum = true`, `PanicNoKextDump = true`, `PowerTimeoutKernelPanic = true`, `ProvideCurrentCpuInfo = true`, `SetApfsTrimTimeout = 0`
   * `Cpuid1Data`: `55060A00 00000000 00000000 00000000` (Comet Lake spoofu), `Cpuid1Mask`: `FFFFFFFF 00000000 00000000 00000000`
   * `SMBIOS`: `MacBookPro16,2` (`UpdateSMBIOSMode = Custom`) + `RestrictEvents.kext` (`revcpu=1`, `revcpuname="Intel(R) Core(TM) Ultra 9 285H"`, `revpatch=sbvmm,cpuname`)
6. **Görüntü (`UEFIGraphicsFB`):**
   * Kurulum aşamasında `WhateverGreen.kext` devre dışı bırakılıp yerine `UEFIGraphicsFB.kext` (`1.0.0`, `OSBundleRequired = Safe Boot`) aktif edildi; kurulum ekranı akıcılığı için `Resolution = 1920x1080` ayarlandı.
7. **Çevrimdışı Kurulum (`UnPlugged`):**
   * `exFAT` bölümdeki `InstallAssistant.pkg` üzerinden `UnPlugged.command` (Symlink yöntemi) ile `Macintosh HD` (APFS) üzerine **macOS 26 Tahoe** kuruldu.

---

## 3. Kurulum Sonrası Sorunlar ve Çözümleri

### A) Siyah Ekran + Çalışan Mouse + Sağ Üst Menü İkonları (`Setup Assistant`)
* **Teşhis:** Kurulum tamamlanmış, `WindowServer` açılmış ve `UEFIGraphicsFB` ekranı sürüyordu; ancak:
  1. `NVRAM -> Add -> prev-lang:kbd` boştu (`<>`) ve `Delete` listesinde her açılışta sıfırlanıyordu.
  2. `PollAppleHotKeys` kapalı olduğu için OpenCore menüsünde `Shift` (Güvenli Mod) çalışmıyordu.
  3. macOS 26 Tahoe'nun `Setup Assistant` penceresi Metal/Liquid Glass (`Solarium`) gerektirdiği için Metal olmayan `UEFIGraphicsFB` üzerinde ana pencere siyah kalıyordu.
* **Çözüm:**
  * `config.plist`: `prev-lang:kbd = en-US:0` ve `PollAppleHotKeys = true` yapıldı.
  * Recovery Terminal üzerinden [`scripts/coz-recovery.sh`](../scripts/coz-recovery.sh) (`coz.sh`) çalıştırılarak:
    * `DisableSolarium = YES`, `reduceTransparency = YES`, `reduceMotion = YES` yazıldı,
    * `dscl -f ".../private/var/db/dslocal/nodes/Default" localonly` ile çevrimdışı yönetici kullanıcı (`mac`) oluşturuldu,
    * `touch .../private/var/db/.AppleSetupDone` ile Setup Assistant atlandı.
  * *"Choose Your Look (Auto)"* adımındaki 10 dakikalık dönme takılması güç tuşuyla kapatıp yeniden açma sonrasında geçilerek masaüstüne ulaşıldı.

### B) Intel Wi-Fi 7 BE200 (`8086:272B`) Sorunu
* **Teşhis:** Klasik `OpenIntelWireless/itlwm` (v2.3.0) macOS Tahoe ve Wi-Fi 7 BE200 desteklemez.
* **Çözüm:** **`Ersiter/Eric-AirportItlwm`** (`FIX31-20261109` Release, `macosx26.4` SDK) paketindeki `AirportItlwm-Tahoe-BE200.kext` (`0x272b8086` destekli) `MinKernel = 25.0.0` ve `boot-args: itlwm_he=1` ile eklendi. Doğrudan macOS Wi-Fi menüsünden ağa bağlanıldı.

### C) USB'siz SSD Açılışı & Lenovo `F12` Sorunu
* **Teşhis:** `EFI/OC` ve `EFI/BOOT/BOOTx64.efi` SSD'deki EFI bölümüne kopyalandıktan sonra USB çıkarılınca Lenovo BIOS'u doğrudan `Windows Boot Manager` başlattı ve `F12` menüsünde OpenCore görünmedi. Lenovo UEFI yazılımı dahili NVMe üzerinde `\EFI\BOOT\BOOTx64.efi` yedek yolunu taramaz; yalnızca UEFI NVRAM'de (`{fwbootmgr}`) kayıtlı girdileri listeler ve `LauncherOption` da `Disabled` idi.
* **Çözüm:**
  1. `config.plist`: `Misc -> Boot -> LauncherOption = Full` eklendi ([`scripts/1-ssd-efi-kur.sh`](../scripts/1-ssd-efi-kur.sh)).
  2. Windows Yönetici CMD üzerinden `EFI/Microsoft` korunarak OpenCore girdisi firmware'e eklendi:
     ```cmd
     mountvol Z: /S
     bcdedit /copy {bootmgr} /d "OpenCore"
     bcdedit /set {GUID} device partition=Z:
     bcdedit /set {GUID} path \EFI\OC\OpenCore.efi
     bcdedit /set {fwbootmgr} displayorder {GUID} /addfirst
     ```
  3. OpenCore menüsünde `Macintosh HD` üzerinde `Ctrl + Enter` ile varsayılan disk seçimi yapıldı.
  4. **BitLocker Notu:** Windows'a girerken `F12 -> Windows Boot Manager` kullanmak BitLocker kurtarma ekranını tetiklemeyi önler.

### D) Sessiz Açılış, Çözünürlük, S0ix Uyku ve Intel Arc (`8086:7D51`) Hızlandırma
* [`scripts/0-hepsi-duzelt.sh`](../scripts/0-hepsi-duzelt.sh):
  * `-v`, `debug=0x100`, `-dbgenhdbg` ve `DebugEnhancer.kext` kapatıldı; `Target = 0`, `SysReport = false`, `Timeout = 2` yapıldı.
  * `UEFI -> Output -> Resolution = Max` (`2880x1800`) açıldı.
  * `pmset sleep 0 hibernatemode 0 standby 0 autopoweroff 0` ile S0ix uyku kilitlenmesi önlendi; UI animasyon gecikmeleri düşürüldü.
* [`scripts/5-grafik-kur.sh`](../scripts/5-grafik-kur.sh):
  * Durum kontrollü ve kaldığı yerden devam eden otomatik `WTLIntelGfx / XeGfx` kurulumu:
    * `Xcode CLT` + `MacPorts-2.12.7-26-Tahoe.pkg` (`llvm-20`, `clang-20`, `meson`, `ninja`, `glslang`, `cmake`) + `SPIRV-LLVM-Translator` + `Rust`
    * Hazır `XeGfx-0.0.48.zip` (`XeGfx.kext`) ve `XeGfxIntelFB-0.10.zip` (`XeGfxIntelFB.kext` → `Info.plist` içine **`0x7d518086`** yamalanarak)
    * Tahoe 26 için derlenen `XeGfxAccel.kext`, `XeGfxAGDC.kext`, `NVMTLDriver.bundle` (+ `air-runtime/libLLVM.dylib`), `libnvmtl_translate.dylib`, `Mesa ANV` + `libdrm`
    * SSD `config.plist` içine `amfi=0x80 ipc_control_port_options=0 xegfx.nvram_trace=0` ve `PciRoot(0x0)/Pci(0x2,0x0)` `AAPL,boot-display` eklenmesi
    * Kurulum sonrası GPU aktivasyonu için `/usr/local/bin/xegfx-aktif-et.sh` ve geri alma için `/usr/local/bin/xegfx-kaldir.sh`
    * **Not:** İlk kurulumda `/usr/local/bin` dizini henüz var olmadığı için `tee` aşamasında durduysa, `mkdir -p /usr/local/bin` düzeltmesiyle `5-grafik-kur.sh` derlenmiş dosyaları atlayıp 2 saniyede aktivasyon scriptini yazar. `XeGfx` bilerek boot anında otomatik yüklenmez; açılış sonrasında `sudo /usr/local/bin/xegfx-aktif-et.sh` ile aşama 7 + AGDC + `WindowServer` yeniden başlatılarak etkinleştirilir.

### E) Touchpad (`VoodooI2C` & Arrow Lake-H I2C `8086:7778-777B`, `7750-7751`)
* **Sorun:** Standart `VoodooI2C` 2.9.1 sadece Sunrise Point – Ice Lake PCI ID'lerini eşleştirir; Arrow Lake-H Serial IO I2C kontrolcülerinin (`8086:7778`, `777A`, `777B`, `7750`, `7751`) PCI kimliklerini içermez. Ayrıca firmware I2C kontrolcülerini `D3hot` uyku durumunda bıraktığı için `VoodooI2CPCILakeController` (PMCSR üzerinden `D0`'a alma) gerekir.
* **Çözüm ([`scripts/6-touchpad-duzelt.sh`](../scripts/6-touchpad-duzelt.sh)):**
  * `WTLI2CArrowLake` yaklaşımıyla `EFI/OC/Kexts/ArrowLakeHI2C.kext` (kodsuz `Info.plist`) oluşturulur (`0x77788086&0xFFFCFFFF 0x77508086&0xFFFEFFFF`, Linux `intel-lpss-pci.c` `bxt_i2c_info` zamanlamaları: `I2CClkRate=133000000`, `42/171/208 ns`, `IOClass`: `VoodooI2C` sürümüne göre `VoodooI2CPCIController` veya `VoodooI2CPCILakeController`).
  * `-vi2c-force-polling` korunur ve yalnızca tek `VoodooInput.kext` kopyası aktif bırakılır; `VoodooPS2Trackpad` / `VoodooPS2Mouse` kapatılır (`VoodooPS2Keyboard` açık kalır).
  * **`SYNA2BA6` (0x06CB:0xCF00) Surface+Button Switch Tespiti (2026-12-02):** `tahoe-rapor-sonra.txt` raporundaki 665 byte'lık HID ReportDescriptor çözümlenince Report ID 6 içinde Digitizer `0x57` (Surface Switch) ve `0x58` (Button Switch) bulunduğu doğrulandı (`VoodooI2CHID` PR #82 / `2026-11-09` öncesi sürümler bu anahtarı açmadığı için touchpad bağlandığı halde imleç hareketi gelmiyordu). `/usr/local/bin/i2c-touchpad-enable` (IOKit `IOHIDDeviceSetReport` Feature Report ID 4 = `{0x04,0x03}` ve Report ID 6 = `{0x06,0x03}`) ve `LaunchDaemon` açılış/uyanma anında anahtarları açar.
* **E. `8086:7D51` Üzerinde `XeGfxIntelFB 0.9.7 (bootvram)` + `XeGfxAGDC` Çözümü (2026-12-02):**
  * Lenovo Arrow Lake-H (`8086:7D51`) dizüstülerde GOP framebuffer stolen memory içinde (`GFX0` BAR'larının dışında) yer aldığı için `UEFIGraphicsFB.kext` kapatılınca macOS ~%25 Apple logosunda takılıyor; açık bırakıldığında da yamasız `XeGfxIntelFB 0.10` ekran belleğini (`boot vram`) bulamayıp `display0`'ı `.Display_boot`'tan alamıyordu.
  * Ayrıca `XeGfxAGDC` (`nvdaAgdcTargets`) `IONDRVFramebuffer` aradığında ilk sırada `.Display_boot` (`IOPlatformDevice`) gelince `IOPCIDevice` bulamayıp `-1` dönüyordu.
  * **Çözüm:** `UEFIGraphicsFB.kext` açılış güvenliği için açık tutulur; `scripts/5-grafik-kur.sh` `XeGfxIntelFB`'yi `samwu07/xegfx-thinkbook14plus-mtl` `bootvram.patch` (konsol aralığını `GFX0`'a ekler, `IOFBDependentID`/`Index`, EDID `NVRMTiming`, Pipe A VBL ve `XeGfxBacklight` ekler) ile derler ve `XeGfxAGDC`'yi `AGDC_FB_CLASS = "XeGfxIntelFramebuffer"` hedefine yamalar. `/usr/local/bin/xegfx-aktif-et.sh` ise hem `agdc`/`heads_piped` doğrulaması hem 90 sn `WindowServer` crash-loop koruması içerir.
