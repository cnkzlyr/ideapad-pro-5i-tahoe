#!/bin/bash
set -euo pipefail

# ==============================================================================
# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / Arrow Lake-H) - Touchpad Duzeltme
#
# Sorun:
#   Standart VoodooI2C 2.9.1 kexti Arrow Lake-H Serial IO I2C kontrolculerini
#   (8086:7778, 777A, 777B ve 8086:7750, 7751) PCI eslesme listesinde icermez.
# Cozum:
#   WTLI2CArrowLake yontemiyle kodsuz ArrowLakeHI2C.kext olusturulur ve
#   VoodooI2C'nin D3hot -> D0 uyandirmasi (VoodooI2CPCILakeController) +
#   Linux bxt_i2c_info zamanlama degerleri ile bu kontrolculeri tanimasi saglanir.
# ==============================================================================

GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"

echo "=== [1/4] Mevcut Touchpad & I2C Durumu Denetleniyor ==="
echo "→ Arrow Lake-H I2C kontrolculeri (PCI):"
ioreg -rc IOPCIDevice -l -w0 2>/dev/null | grep -B1 -A4 -E '7778|777a|777b|7750|7751' | head -n 30 || echo "  (PCI I2C bulunamadi)"
echo "→ ACPI I2C/Touchpad dugumleri:"
ioreg -p IOACPIPlane -l -w0 2>/dev/null | grep -E 'TPD|SYNA|ELAN|PNP0C50|MSFT000' | head -n 15 || true
echo "→ Yuklu VoodooI2C kontrolcu/HID durumu:"
ioreg -rc VoodooI2CPCILakeController -l -w0 2>/dev/null | grep -E 'VoodooI2C|IOPCIMatch|COMP' | head -n 10 || echo "  (Su an bagli VoodooI2CPCILakeController yok)"
ioreg -rc VoodooI2CHIDDevice -l -w0 2>/dev/null | head -n 5 || true
echo ""

echo "=== [2/4] Dahili SSD EFI bolumu baglaniyor ==="
EFI_SLICE=$(diskutil list internal physical | awk '/ EFI /{print $NF; exit}')
if [ -z "${EFI_SLICE:-}" ]; then
  echo "HATA: Dahili SSD'de EFI bolumu bulunamadi!"
  exit 1
fi

sudo diskutil mount "$EFI_SLICE" >/dev/null || true
MNT=$(diskutil info "$EFI_SLICE" | awk -F': *' '/Mount Point/{print $2}')
CFG="$MNT/EFI/OC/config.plist"
KEXT_DIR="$MNT/EFI/OC/Kexts"

if [ ! -f "$CFG" ]; then
  echo "HATA: $CFG bulunamadi!"
  exit 1
fi

sudo cp -p "$CFG" "$CFG.oncesi-touchpad"
echo "✓ Yedek alindi: $CFG.oncesi-touchpad"

echo "=== [3/4] VoodooI2C sinifi kontrol ediliyor & ArrowLakeHI2C.kext olusturuluyor ==="
IOCLASS="VoodooI2CPCILakeController"
VI2C_BIN="$KEXT_DIR/VoodooI2C.kext/Contents/MacOS/VoodooI2C"
if [ -f "$VI2C_BIN" ]; then
  if grep -Faoq "VoodooI2CPCILakeController" "$VI2C_BIN" 2>/dev/null; then
    IOCLASS="VoodooI2CPCILakeController"
    echo "✓ VoodooI2C 2.9.1 uyumlu sinif bulundu: $IOCLASS"
  else
    IOCLASS="VoodooI2CPCIController"
    echo "! Yeni VoodooI2C algilandi, fallback sinif kullanilacak: $IOCLASS"
  fi
else
  echo "UYARI: $VI2C_BIN bulunamadi, varsayilan $IOCLASS yaziliyor."
fi

AL_KEXT="$KEXT_DIR/ArrowLakeHI2C.kext"
sudo mkdir -p "$AL_KEXT/Contents"
sudo tee "$AL_KEXT/Contents/Info.plist" >/dev/null <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>English</string>
	<key>CFBundleGetInfoString</key>
	<string>Arrow Lake-H LPSS I2C controller personality for VoodooI2C (8086:7778-777B, 7750-7751)</string>
	<key>CFBundleIdentifier</key>
	<string>org.cnkzlyr.ArrowLakeHI2C</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>ArrowLakeHI2C</string>
	<key>CFBundlePackageType</key>
	<string>KEXT</string>
	<key>CFBundleShortVersionString</key>
	<string>1.0.0</string>
	<key>CFBundleSignature</key>
	<string>????</string>
	<key>CFBundleVersion</key>
	<string>1.0.0</string>
	<key>IOKitPersonalities</key>
	<dict>
		<key>VoodooI2CPCIArrowLakeHController</key>
		<dict>
			<key>CFBundleIdentifier</key>
			<string>com.alexandred.VoodooI2C</string>
			<key>I2CClkRate</key>
			<integer>133000000</integer>
			<key>I2CSclFallingTimeNs</key>
			<integer>208</integer>
			<key>I2CSdaFallingTimeNs</key>
			<integer>171</integer>
			<key>I2CSdaHoldTimeNs</key>
			<integer>42</integer>
			<key>IOClass</key>
			<string>${IOCLASS}</string>
			<key>IOPCIMatch</key>
			<string>0x77788086&amp;0xFFFCFFFF 0x77508086&amp;0xFFFEFFFF</string>
			<key>IOProbeScore</key>
			<integer>9999</integer>
			<key>IOProviderClass</key>
			<string>IOPCIDevice</string>
		</dict>
	</dict>
	<key>OSBundleLibraries</key>
	<dict>
		<key>com.alexandred.VoodooI2C</key>
		<string>2.0</string>
		<key>com.apple.kpi.iokit</key>
		<string>14</string>
	</dict>
	<key>OSBundleRequired</key>
	<string>Root</string>
</dict>
</plist>
PLIST
echo "✓ Olusturuldu: $AL_KEXT/Contents/Info.plist"

echo "=== [4/4] config.plist guncelleniyor (-vi2c-force-polling + Kernel->Add) ==="
sudo python3 - <<PY "$CFG" "$GUID"
import plistlib, sys

cfg_path, guid = sys.argv[1], sys.argv[2]
with open(cfg_path, 'rb') as f:
    cfg = plistlib.load(f)

# 1) Ensure -vi2c-force-polling in boot-args
nv = cfg.setdefault('NVRAM', {}).setdefault('Add', {}).setdefault(guid, {})
args = nv.get('boot-args', '')
tokens = args.split()
if '-vi2c-force-polling' not in tokens:
    tokens.append('-vi2c-force-polling')
nv['boot-args'] = ' '.join(tokens)

# 2) Ensure VoodooI2C + VoodooI2CHID are enabled, avoid duplicate VoodooInput, and add ArrowLakeHI2C.kext
kadd = cfg.setdefault('Kernel', {}).setdefault('Add', [])

# Remove existing ArrowLakeHI2C entries to re-insert cleanly right after VoodooI2CHID/VoodooI2C
kadd = [e for e in kadd if e.get('BundlePath') != 'ArrowLakeHI2C.kext']

ps2_vinput_enabled = any(
    e.get('BundlePath', '').startswith('VoodooPS2Controller.kext') and 'VoodooInput.kext' in e.get('BundlePath', '') and e.get('Enabled')
    for e in kadd
)

insert_idx = len(kadd)
for idx, e in enumerate(kadd):
    bp = e.get('BundlePath', '')
    if bp in (
        'VoodooI2C.kext',
        'VoodooI2C.kext/Contents/PlugIns/VoodooI2CServices.kext',
        'VoodooI2C.kext/Contents/PlugIns/VoodooGPIO.kext',
        'VoodooI2CHID.kext',
    ):
        e['Enabled'] = True
    if bp == 'VoodooI2C.kext/Contents/PlugIns/VoodooInput.kext':
        e['Enabled'] = not ps2_vinput_enabled
    if bp in ('VoodooI2CHID.kext', 'VoodooI2C.kext'):
        insert_idx = idx + 1

entry = {
    'Arch': 'Any',
    'BundlePath': 'ArrowLakeHI2C.kext',
    'Comment': 'Arrow Lake-H I2C controller IDs (8086:7778-777B, 7750-7751)',
    'Enabled': True,
    'ExecutablePath': '',
    'MaxKernel': '',
    'MinKernel': '',
    'PlistPath': 'Contents/Info.plist',
}
kadd.insert(insert_idx, entry)
cfg['Kernel']['Add'] = kadd

with open(cfg_path, 'wb') as f:
    plistlib.dump(cfg, f)

print("✓ Kernel->Add sirasina ArrowLakeHI2C.kext eklendi (indeks:", insert_idx, ")")
print("✓ Guncel boot-args:", nv['boot-args'])
PY

echo ""
echo "====================================================================="
echo "✓ TOUCHPAD YAMASI TAMAMLANDI!"
echo "Yeniden baslattiktan sonra kontrol etmek istersen Terminal'de calistir:"
echo "  ioreg -rc VoodooI2CPCILakeController -l -w0 | grep -E 'IOPCIMatch|I2CClkRate|COMP'"
echo "  ioreg -rc VoodooI2CHIDDevice | head -n 10"
echo "====================================================================="
