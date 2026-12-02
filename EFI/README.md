# OpenCore EFI — Lenovo IdeaPad Pro 5i (Core Ultra 9 285H), macOS 26 Tahoe

Bu bilgisayarda çalışan EFI'nin birebir kopyası (2026-12-02). `EFI/Microsoft` (Windows) dahil değildir.

> [!WARNING]
> `OC/config.plist → PlatformInfo → Generic` içindeki `MLB`, `SystemSerialNumber`, `SystemUUID` değerleri
> `REDACTED-*` ile değiştirildi, `ROM` boşaltıldı. Kendi SMBIOS değerlerinizi (GenSMBIOS, `MacBookPro16,2`) girin.

| Yol | Ne |
|---|---|
| `Boot/BOOTx64.efi` | OpenCore başlatıcısı (Windows'un orijinali diskte `BOOTx64.efi.winbak` olarak yedeklenir, depoda yok) |
| `OC/ACPI` | Yamalı `DSDT.aml` (PCHS korumaları, PU2C/PU3C, `_DEP`, XHCI, OSYS), `APIC.aml` (Local APIC girdili MADT), SSDT'ler |
| `OC/Kexts` | Lilu, VirtualSMC, VoodooI2C + `ArrowLakeHI2C`, `AirportItlwm-Tahoe-BE200` (Wi-Fi 7), Intel BT, `UEFIGraphicsFB`, ... |
| `OC/Drivers` | OpenRuntime, OpenCanopy, HfsPlus, apfs_aligned, ResetNvramEntry |
| `OC/config.plist` | Güncel config. Sürüm geçmişi: `git log -p -- EFI/OC/config.plist`, açıklamalar [`DOCS/DEGISIKLIK-GECMISI.md`](../DOCS/DEGISIKLIK-GECMISI.md) |

Önemli ayarlar: firmware `DMAR` + `APIC` tabloları silinir (EXITBS donması), `SetApfsTrimTimeout=0`, `LauncherOption=Full`,
SIP `csr-active-config=0xA03`, boot-args `keepsyms=1 -vi2c-force-polling -igfxvesa -lilubetaall itlwm_he=1 amfi=0x80 ipc_control_port_options=0 xegfx.nvram_trace=0`.

Kurulum: [`DOCS/OFFLINE-KURULUM.md`](../DOCS/OFFLINE-KURULUM.md) veya [`scripts/1-ssd-efi-kur.sh`](../scripts/1-ssd-efi-kur.sh).
