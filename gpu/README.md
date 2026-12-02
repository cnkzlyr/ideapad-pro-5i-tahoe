# Intel Arc (8086:7D51) GPU sürücüleri

| Klasör | Ne |
|---|---|
| `binaries/Extensions/` | Kurulu `XeGfx`, `XeGfxAccel`, `XeGfxAGDC`, `XeGfxIntelFB` kextleri (macOS 26, x86_64) |
| `binaries/GPUBundles.tar.xz` | `/Library/GPUBundles`: Metal plugin (`NVMTLDriver.bundle`), Mesa ANV + libdrm (`nvmtl/`), `nvmtl-allow.txt` |
| `patches/wtlintelgfx/` | WTLIntelGfx `137618a` üzerine 6 yerel yama (`git am` ile uygulanır) |
| `patches/xegfxintelfb/` | XeGfxIntelFB 0.9.7 + samwu07 bootvram üzerine uyarlanır VBL yaması |
| `licenses/` | Üçüncü parti lisanslar |
| `kur-offline.sh` | İnternetsiz kurulum: `sudo bash gpu/kur-offline.sh` (geri: `... geri`) |

Ayrıntılı kılavuz: [`DOCS/GPU-HIZLANDIRMA.md`](../DOCS/GPU-HIZLANDIRMA.md).

Kaynaktan derleme: `scripts/5-grafik-kur.sh` ile WTLIntelGfx'i `137618a`'ya getirip `git am gpu/patches/wtlintelgfx/*.patch`,
sonra `build/build_xegfx.sh` ve `build/build_xegfxaccel.sh`.

İkililer yalnızca kişisel, ticari olmayan kullanım içindir (zero-copy flip kodu PolyForm Noncommercial 1.0.0).
