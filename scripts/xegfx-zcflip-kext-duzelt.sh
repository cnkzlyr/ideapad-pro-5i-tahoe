#!/bin/bash
# ==============================================================================
# Ham XeGfx.kext yerine xgFlipInit/xgFlipMap/xgFlipUnmap destekli yamali
# XeGfx.kext'i kurar ve AuxKC'yi guvenle yeniden derler.
# (Zero-copy flip fail=3 / zcflip=0 sorununu cozer; diger kext/pluginlere dokunmaz.)
#
# Kullanim: sudo bash ~/ideapad-pro-5i-tahoe/scripts/xegfx-zcflip-kext-duzelt.sh
# ==============================================================================
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo bash $0"; exit 1; }

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
SRC="$REPO/gpu/binaries/Extensions/XeGfx.kext"
EXT="/Library/Extensions"
D="/Library/XeGfx"
KC="/Library/KernelCollections/AuxiliaryKernelExtensions.kc"
KB="/System/Library/KernelCollections/BootKernelExtensions.kc"
KS="/System/Library/KernelCollections/SystemKernelExtensions.kc"
KARG=(--allow-missing-kdk)
[ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)

[ -f "$SRC/Contents/MacOS/XeGfx" ] || { echo "HATA: $SRC bulunamadi!"; exit 1; }
grep -a -q "xgFlipMap" "$SRC/Contents/MacOS/XeGfx" || { echo "HATA: Kaynak XeGfx.kext icinde xgFlipMap yok!"; exit 1; }
grep -a -q "mtl_guc_70.bin" "$SRC/Contents/MacOS/XeGfx" || { echo "HATA: Kaynak XeGfx.kext icinde mtl_guc_70.bin yok!"; exit 1; }

BK="$D/xegfx-zc-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp -p "$KC" "$BK/"
[ -d "$EXT/XeGfx.kext" ] && ditto "$EXT/XeGfx.kext" "$BK/XeGfx.kext"
echo "✓ Yedek alindi: $BK"

OLD_KEXTS=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}')

echo "→ Yamali XeGfx.kext (xgFlipInit/xgFlipMap/xgFlipUnmap) kopyalaniyor..."
rm -rf "$EXT/XeGfx.kext.new"
ditto --norsrc --noextattr "$SRC" "$EXT/XeGfx.kext.new"
find "$EXT/XeGfx.kext.new" -name '._*' -delete
chown -R root:wheel "$EXT/XeGfx.kext.new"
chmod -R 755 "$EXT/XeGfx.kext.new"
rm -rf "$EXT/XeGfx.kext"
mv "$EXT/XeGfx.kext.new" "$EXT/XeGfx.kext"

echo "→ AuxKC derleniyor (~30-60 sn)..."
NEW_KC="$KC.zc-new"
rm -f "$NEW_KC"
restore() {
  rm -rf "$EXT/XeGfx.kext"
  [ -d "$BK/XeGfx.kext" ] && ditto "$BK/XeGfx.kext" "$EXT/XeGfx.kext"
}
if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW_KC" -z > "$BK/kmutil.log" 2>&1; then
  echo "HATA: AuxKC derlenemedi ($BK/kmutil.log). Eski XeGfx.kext geri yuklendi."
  restore
  exit 1
fi

INS=$(kmutil inspect -a x86_64 -A "$NEW_KC" 2>/dev/null)
miss=0
for b in $OLD_KEXTS; do
  grep -q "^$b[[:space:]]" <<< "$INS" || { echo "EKSIK KEXT: $b"; miss=1; }
done
if [ "$miss" != 0 ]; then
  echo "HATA: Yeni AuxKC'de eksik kext var. Geri alindi."
  rm -f "$NEW_KC"
  restore
  exit 1
fi

mv -f "$NEW_KC" "$KC"
rm -f "$D/autostart.disabled" "$D/autostart.inprogress"
touch "$D/akici" "$D/hz120"

echo ""
echo "======================================================================"
echo "✓ YAMALI XeGfx.kext (xgFlipInit/xgFlipMap/xgFlipUnmap) KURULDU!"
echo "  Simdi yeniden baslatin:  sudo reboot"
echo "  Acilinca dogrulama:      bash ~/Downloads/IDEAPAD-120HZ-KIT/120HZ-DOGRULA.sh"
echo "  Beklenen: debug.nvaccel_iop_zcflip: 1, async>0, fail=0, cache hit>0"
echo "======================================================================"
