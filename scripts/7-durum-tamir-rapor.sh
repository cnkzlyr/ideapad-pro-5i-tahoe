#!/bin/bash
set -u

# ==============================================================================
# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H) - macOS 26 Tahoe
# Tam Durum Tespiti (Once) + Eksiklerin Otomatik Kurulumu/Tamiri + Log (Sonra)
#
# - Reboot ETMEZ, WindowServer'i kapatmaz.
# - Masaustune iki .txt raporu kaydeder:
#     ~/Desktop/tahoe-rapor-once.txt
#     ~/Desktop/tahoe-rapor-sonra.txt
# - Kisisel SMBIOS seri numaralarini raporlara YAZMAZ.
# ==============================================================================

if [ "$(id -u)" = 0 ]; then
  echo "Normal kullanici olarak calistirin (sudo bash ... degil, bash ...); sudo gerektiginde kendi ister."
  exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DESK="$HOME/Desktop"
mkdir -p "$DESK"
RAPOR_ONCE="$DESK/tahoe-rapor-once.txt"
RAPOR_SONRA="$DESK/tahoe-rapor-sonra.txt"
GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"

echo "Sudo yetkisi aliniyor (SSD EFI ve /Library kontrolu icin)..."
sudo -v || { echo "Sudo yetkisi alinamadi."; exit 1; }
( while kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) &
KEEPALIVE=$!
trap 'kill $KEEPALIVE 2>/dev/null || true' EXIT

rapor_al() {
  local OUT="$1"
  local ETIKET="$2"
  {
    echo "========================================================================"
    echo "TAHOE SISTEM RAPORU ($ETIKET) - $(date '+%Y-%m-%d %H:%M:%S')"
    echo "========================================================================"
    echo ""

    echo "--- [1] macOS Surumu, SIP & NVRAM ---"
    sw_vers || true
    uname -a || true
    csrutil status 2>&1 || true
    echo "NVRAM boot-args: $(nvram ${GUID}:boot-args 2>&1 || true)"
    echo "NVRAM xeintelfb-starts: $(nvram ${GUID}:xeintelfb-starts 2>&1 || true)"
    echo ""

    echo "--- [2] Ekran & Grafik Durumu (Live) ---"
    system_profiler SPDisplaysDataType 2>&1 || true
    echo "IOFramebuffer siniflari:"
    ioreg -rc IOFramebuffer -l -w0 2>/dev/null | grep -E '\+-o |IOClass|IOName|MetalPluginName|VRAM|DisplayPipe|xeintelfb' | head -n 45 || true
    echo "XeGfx / AGDC / Accel servisleri:"
    ioreg -rc NMXAccel -l -w0 2>/dev/null | grep -E '\+-o |IOClass|MetalPluginName|NVAccel|heads' | head -n 25 || true
    ioreg -rc XeGfxDeviceControl -l -w0 2>/dev/null | head -n 15 || true
    ioreg -rc XeGfxResident -l -w0 2>/dev/null | head -n 40 || true
    echo "Sysctl xegfx / nvaccel:"
    sysctl debug.xegfx_stage debug.xegfx_results debug.xegfx_running debug.xegfx_progress debug.xegfx_agdc debug.xegfx_agdc_k5 debug.nvaccelfb debug.nvaccel_iop debug.nvaccel_heads_published debug.nvaccel_heads_piped 2>&1 || true
    echo ""

    echo "--- [3] Touchpad, I2C, GPIO, Ses, Wi-Fi, BT (PCI & ACPI) ---"
    echo "PCI cihazlar (7778/777a/777b/7750/7751 I2C + 7d51 GPU + 7728 Audio + 272b WiFi):"
    python3 - <<'PY' 2>&1 || true
import subprocess, re
txt = subprocess.check_output(['ioreg', '-rc', 'IOPCIDevice', '-l', '-w0'], text=True, errors='replace')
cur = []
keep_re = re.compile(r'("vendor-id"|"device-id"|"name"|"model"|"IOClass"|"IONameMatched"|7778|777a|777b|7750|7751|7d51|7728|272b)', re.I)
blocks = re.split(r'(?=\+-o )', txt)
for b in blocks:
    if re.search(r'(7778|777a|777b|7750|7751|7d51|7728|272b)', b, re.I):
        lines = [b.splitlines()[0]] + [l for l in b.splitlines()[1:] if keep_re.search(l)]
        print('\n'.join(lines[:15]))
        print('---')
PY
    echo "Yuklu VoodooI2C / HID / PS2:"
    ioreg -rc VoodooI2CPCILakeController -l -w0 2>/dev/null | head -n 20 || true
    ioreg -rc VoodooI2CPCIController -l -w0 2>/dev/null | head -n 20 || true
    ioreg -rc VoodooI2CDeviceNub -l -w0 2>/dev/null | head -n 25 || true
    ioreg -rc VoodooI2CHIDDevice -l -w0 2>/dev/null | grep -v '"Elements"' | head -n 25 || true
    ioreg -rc VoodooI2CPrecisionTouchpadHIDEventDriver -l -w0 2>/dev/null | head -n 20 || true
    ioreg -rc VoodooPS2Trackpad -l -w0 2>/dev/null | head -n 10 || true
    [ -x /usr/local/bin/i2c-touchpad-enable ] && echo "i2c-touchpad-enable log:" && tail -n 10 /tmp/i2c-touchpad-enable.log 2>/dev/null || true
    [ -f /tmp/xegfx-aktif-et.log ] && echo "xegfx-aktif-et log:" && cat /tmp/xegfx-aktif-et.log 2>/dev/null || true
    echo "ACPI I2C / Touchpad / GPI0 dugumleri:"
    ioreg -p IOACPIPlane -l -w0 2>/dev/null | grep -E -B1 -A6 'TPD|ELAN|SYNA|PNP0C50|MSFT000|GPI0|I2C[0-5]' | head -n 90 || true
    echo ""

    echo "--- [4] Yuklu Ucuncu Parti Kextler (kmutil showloaded) ---"
    kmutil showloaded --no-kernel-components 2>/dev/null | grep -vi '^com\.apple\.' | head -n 60 || kextstat | grep -v 'com.apple.' | head -n 60 || true
    echo ""

    echo "--- [5] SSD EFI & OpenCore config.plist Ozeti (Seri Nosuz) ---"
    EFI_SLICE=$(diskutil list internal physical | awk '/ EFI /{print $NF; exit}')
    echo "SSD EFI_SLICE: ${EFI_SLICE:-BULUNAMADI}"
    if [ -n "${EFI_SLICE:-}" ]; then
      sudo diskutil mount "$EFI_SLICE" >/dev/null 2>&1 || true
      MNT=$(diskutil info "$EFI_SLICE" | awk -F': *' '/Mount Point/{print $2}')
      echo "Mount Point: ${MNT:-YOK}"
      if [ -n "${MNT:-}" ] && [ -d "$MNT/EFI/OC" ]; then
        echo "EFI/OC/ACPI: $(ls -1 "$MNT/EFI/OC/ACPI" 2>/dev/null | tr '\n' ' ')"
        echo "EFI/OC/Kexts: $(ls -1 "$MNT/EFI/OC/Kexts" 2>/dev/null | tr '\n' ' ')"
        if [ -f "$MNT/EFI/OC/Kexts/ArrowLakeHI2C.kext/Contents/Info.plist" ]; then
          echo "ArrowLakeHI2C.kext/Info.plist mevcut (IOClass/IOPCIMatch):"
          grep -E -A1 'IOClass|IOPCIMatch' "$MNT/EFI/OC/Kexts/ArrowLakeHI2C.kext/Contents/Info.plist" || true
        else
          echo "ArrowLakeHI2C.kext YOK!"
        fi
        CFG="$MNT/EFI/OC/config.plist"
        if [ -f "$CFG" ]; then
          sudo python3 - <<'PY' "$CFG" "$GUID" 2>&1 || true
import plistlib, sys
cfg_p, guid = sys.argv[1], sys.argv[2]
with open(cfg_p, 'rb') as f:
    c = plistlib.load(f)
mb = c.get('Misc', {}).get('Boot', {})
md = c.get('Misc', {}).get('Debug', {})
uo = c.get('UEFI', {}).get('Output', {})
print("Misc.Boot:", {k: mb.get(k) for k in ('Timeout', 'LauncherOption', 'HideAuxiliary')})
print("Misc.Debug:", {k: md.get(k) for k in ('AppleDebug', 'ApplePanic', 'Target', 'SysReport')})
print("UEFI.Output.Resolution:", uo.get('Resolution'))
nv = c.get('NVRAM', {}).get('Add', {}).get(guid, {})
print("config boot-args:", nv.get('boot-args'))
dp = c.get('DeviceProperties', {}).get('Add', {})
print("DeviceProperties GFX0:", dp.get('PciRoot(0x0)/Pci(0x2,0x0)'))
print("ACPI.Add:")
for a in c.get('ACPI', {}).get('Add', []):
    print(f"  - [{a.get('Enabled')}] {a.get('Path')}")
print("ACPI.Patch:")
for p in c.get('ACPI', {}).get('Patch', []):
    print(f"  - [{p.get('Enabled')}] {p.get('Comment')}")
print("Kernel.Add:")
for k in c.get('Kernel', {}).get('Add', []):
    print(f"  - [{k.get('Enabled')}] {k.get('BundlePath')} (exec={k.get('ExecutablePath')})")
PY
        fi
      fi
    fi
    echo ""

    echo "--- [6] XeGfx / Metal Kurulum Dosyalari Kontrolu ---"
    check_path() {
      if [ -e "$1" ]; then echo "  [OK] $1"; else echo "  [EKSIK] $1"; fi
    }
    echo "Xcode CLT: $(xcode-select -p 2>&1 || echo EKSIK)"
    check_path "/opt/local/bin/port"
    check_path "/opt/local/libexec/llvm-20/bin/llvm-config"
    check_path "$HOME/.local/nvgfx-llvm/lib/pkgconfig/LLVMSPIRVLib.pc"
    check_path "$HOME/.cargo/bin/cargo"
    check_path "$HOME/src/xe-userland/prefix/lib/libvulkan_intel.dylib"
    check_path "$HOME/src/xe-userland/prefix/lib/libdrm.2.dylib"
    check_path "$HOME/src/XeGfx-build/plugin/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
    check_path "$HOME/src/XeGfx-build/xlate/libnvmtl_translate.dylib"
    check_path "$HOME/src/XeGfx-build/kexts/XeGfxAccel/26/XeGfxAccel.kext"
    check_path "$HOME/src/XeGfx-build/kexts/XeGfxAGDC/XeGfxAGDC.kext"
    check_path "$HOME/src/WTLIntelGfx/out/XeGfx.kext"
    check_path "/Library/Extensions/XeGfx.kext"
    check_path "/Library/Extensions/XeGfxAccel.kext"
    check_path "/Library/Extensions/XeGfxAGDC.kext"
    check_path "/Library/Extensions/XeGfxIntelFB.kext"
    if [ -f "/Library/Extensions/XeGfxIntelFB.kext/Contents/Info.plist" ]; then
      echo "  XeGfxIntelFB IOPCIMatch: $(/usr/libexec/PlistBuddy -c 'Print :IOKitPersonalities:XeGfxIntelFramebuffer:IOPCIMatch' /Library/Extensions/XeGfxIntelFB.kext/Contents/Info.plist 2>&1)"
    fi
    check_path "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver"
    check_path "/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS/air-runtime/libLLVM.dylib"
    check_path "/Library/GPUBundles/nvmtl/libnvmtl_translate.dylib"
    check_path "/Library/GPUBundles/nvmtl/libvulkan_intel.dylib"
    check_path "/Library/GPUBundles/nvmtl/libdrm.2.dylib"
    check_path "/Library/GPUBundles/nvmtl/intel_icd.json"
    check_path "/Library/GPUBundles/nvmtl-allow.txt"
    check_path "/usr/local/bin/xegfx-aktif-et.sh"
    check_path "/usr/local/bin/xegfx-kaldir.sh"
    echo "AuxKC kextleri (XeGfx):"
    kmutil inspect -a x86_64 -A /Library/KernelCollections/AuxiliaryKernelExtensions.kc 2>/dev/null | grep -iE 'xegfx|nmintel|voodoo' || true
    echo ""

    echo "--- [7] Guc (pmset) & Arayuz Ayarlari ---"
    pmset -g 2>&1 || true
    echo "DisableSolarium: $(defaults read -g com.apple.SwiftUI.DisableSolarium 2>&1 || true)"
    echo "reduceTransparency: $(defaults read com.apple.universalaccess reduceTransparency 2>&1 || true)"
    echo "reduceMotion: $(defaults read com.apple.universalaccess reduceMotion 2>&1 || true)"
    echo ""

    echo "--- [8] Son Sistem Panik / WindowServer Loglari ---"
    ls -lt /Library/Logs/DiagnosticReports 2>/dev/null | head -n 15 || true
    LATEST_PANIC=$(ls -t /Library/Logs/DiagnosticReports/*.panic /Library/Logs/DiagnosticReports/*panic*.ips /Library/Logs/DiagnosticReports/WindowServer* 2>/dev/null | head -n 1 || true)
    if [ -n "${LATEST_PANIC:-}" ]; then
      echo "Son rapor: $LATEST_PANIC"
      head -n 35 "$LATEST_PANIC" 2>/dev/null || true
    fi
    if sysctl debug.xegfx_log >/dev/null 2>&1; then
      echo "debug.xegfx_log son 35 satir:"
      sysctl -b debug.xegfx_log 2>/dev/null | tail -n 35 || true
    fi
    echo "Son 5 dk kernel log (VoodooI2C/XeGfx/NVAccel/AGDC):"
    log show --last 5m --predicate 'eventMessage CONTAINS "VoodooI2C" OR eventMessage CONTAINS "XeGfx" OR eventMessage CONTAINS "NVAccel" OR eventMessage CONTAINS "AGDC"' --style compact 2>/dev/null | tail -n 50 || true
    echo "==================== RAPOR SONU ($ETIKET) ===================="
  } > "$OUT" 2>&1
}

echo "=== [1/3] Mevcut durum analiz ediliyor -> $RAPOR_ONCE ==="
rapor_al "$RAPOR_ONCE" "ONCE"
echo "✓ Ilk rapor yazildi: $RAPOR_ONCE"

echo ""
echo "=== [2/3] Yardimci scriptler hazirlaniyor ve eksikler tamamlaniyor ==="
echo "→ Tum script paketi GitHub'dan ~/tahoe-setup icine guncelleniyor..."
mkdir -p "$HOME/tahoe-setup"
if curl -fsSL https://github.com/cnkzlyr/ideapad-pro-5i-tahoe/archive/refs/heads/main.tar.gz \
  | tar -xz --strip-components=1 -C "$HOME/tahoe-setup" 2>/dev/null; then
  WORK_DIR="$HOME/tahoe-setup/scripts"
  chmod +x "$WORK_DIR"/*.sh
else
  WORK_DIR="$SCRIPT_DIR"
fi
if [ ! -f "$WORK_DIR/0-hepsi-duzelt.sh" ] || [ ! -f "$WORK_DIR/5-grafik-kur.sh" ] || [ ! -f "$WORK_DIR/6-touchpad-duzelt.sh" ]; then
  echo "HATA: Yardimci scriptler indirilemedi/bulunamadi."
  exit 1
fi

echo "→ (A) Sessiz acilis, 2880x1800 cozunurluk, S0ix uyku ve performans ayarlari uygulaniyor..."
bash "$WORK_DIR/0-hepsi-duzelt.sh" || echo "UYARI: 0-hepsi-duzelt.sh icinde bir adim hata verdi."

echo "→ (B) Arrow Lake-H I2C Touchpad (ArrowLakeHI2C.kext) yamasi uygulaniyor..."
bash "$WORK_DIR/6-touchpad-duzelt.sh" || echo "UYARI: 6-touchpad-duzelt.sh icinde bir adim hata verdi."

echo "→ (C) Intel Arc (8086:7D51) GPU eksikleri kontrol edilip tamamlaniyor..."
if ! xcode-select -p >/dev/null 2>&1; then
  echo "UYARI: Xcode Command Line Tools kurulu degil. Grafik derlemesi icin once Xcode CLT kurulmali."
  xcode-select --install 2>/dev/null || true
else
  bash "$WORK_DIR/5-grafik-kur.sh" || echo "UYARI: 5-grafik-kur.sh icinde bir adim hata verdi."
fi

echo ""
echo "=== [3/3] Islem sonrasi rapor hazirlaniyor (reboot YAPILMIYOR) -> $RAPOR_SONRA ==="
rapor_al "$RAPOR_SONRA" "SONRA"
echo "✓ Sonraki rapor yazildi: $RAPOR_SONRA"

echo ""
echo "========================================================================"
echo "✓ TAMAMLANDI! (Bilgisayar yeniden baslatilmadi)"
echo "Masaustunde olusan su 2 dosyayi paylasabilirsin:"
echo "  1) $RAPOR_ONCE"
echo "  2) $RAPOR_SONRA"
echo "========================================================================"
