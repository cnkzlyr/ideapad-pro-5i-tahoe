# Sıfırdan / internetsiz kurulum kılavuzu

Bu depo, kurulum sonrası her şeyin **internet gerekmeden** geri kurulabilmesi için hazırlandı:
OpenCore EFI'si (Wi-Fi kexti dahil), GPU sürücüleri ve Metal plugin hazır derlenmiş olarak buradadır.

> [!WARNING]
> `EFI/OC/config.plist` içindeki **SMBIOS seri numaraları silinmiştir** (`PlatformInfo → Generic`:
> `MLB`, `SystemSerialNumber`, `SystemUUID`, `ROM`). Kendi değerlerinizi (GenSMBIOS ile, model `MacBookPro16,2`)
> girmeden iCloud/iMessage kullanmayın. Var olan bir kurulumu geri yüklüyorsanız eski `config.plist`'inizdeki
> değerleri aynen geri koyun, yoksa Mac "yeni cihaz" gibi görünür.

## 0. Neler gerekir

- macOS 26 Tahoe kurulu (ya da kurulum USB'si) Lenovo IdeaPad Pro 5i, Core Ultra 9 285H
- Bu deponun bir kopyası (USB bellekte ya da diskte): `git clone` veya GitHub'dan ZIP

## 1. Açılış (EFI)

1. EFI bölümünü bağlayın: `sudo diskutil mount disk0s1` (USB için ilgili disk).
2. **Önce yedek alın**: `cp -R /Volumes/EFI/EFI ~/EFI-yedek-$(date +%F)`.
3. Bu depodaki `EFI/OC` klasörünü ve `EFI/Boot/BOOTx64.efi`'yi (OpenCore başlatıcısı) EFI bölümüne kopyalayın. `EFI/Microsoft` klasörüne **dokunmayın** (Windows açılışı).
4. `config.plist → PlatformInfo → Generic` alanlarındaki `REDACTED-*` değerlerini ve boş `ROM`'u kendi SMBIOS değerlerinizle değiştirin.
5. Ayrıntılı, Windows ile ortak EFI için: [`scripts/1-ssd-efi-kur.sh`](../scripts/1-ssd-efi-kur.sh).

Wi-Fi (Intel BE200) `EFI/OC/Kexts/AirportItlwm-Tahoe-BE200.kext` (Eric-AirportItlwm FIX31) ile açılıştan itibaren çalışır (`itlwm_he=1`); internet için
ayrıca bir şey kurmak gerekmez. Bluetooth için `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup` EFI'dedir.

## 2. Sistem ayarları ve touchpad

```sh
bash scripts/0-hepsi-duzelt.sh        # sessiz açılış, 2880x1800, uyku koruması, UI hızlandırma
bash scripts/6-touchpad-duzelt.sh     # Arrow Lake-H I2C touchpad
```

## 3. GPU hızlandırma (internetsiz)

```sh
sudo bash gpu/kur-offline.sh          # kextler + Metal plugin + AuxKC + açılış servisi
```
Yeniden başlatın. Giriş ekranında ~1 dk sonra ekran bir kez kararır: GPU devrededir. Ayrıntılar:
[`GPU-HIZLANDIRMA.md`](GPU-HIZLANDIRMA.md).

Kaynaktan derlemek isterseniz (internet gerekir): [`scripts/5-grafik-kur.sh`](../scripts/5-grafik-kur.sh) ve
yerel yamalar [`gpu/patches/`](../gpu/patches).

## 4. Kontrol

```sh
bash scripts/2-donanim-kontrol.sh
bash scripts/7-durum-tamir-rapor.sh
cat /Library/XeGfx/autostart.log
sysctl debug.xegfx_stage debug.nvaccel_iop_ok debug.nvaccel_iop_zcflip
```

## Geri alma

| Ne | Komut |
|---|---|
| GPU kurulumu | `sudo bash gpu/kur-offline.sh geri` + yeniden başlat |
| Açılışta otomatik GPU | `sudo bash scripts/xegfx-otomatik.sh kaldir` |
| 120 Hz | `sudo bash scripts/xegfx-120hz.sh geri` |
| GPU tamamen | `sudo /usr/local/bin/xegfx-kaldir.sh` |
| EFI | 1. adımdaki yedeği geri kopyalayın |
