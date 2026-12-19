#!/bin/bash
# ==============================================================================
# Lenovo IdeaPad Pro 5i (285H / Arc 140T) — Ikon Bozuklugu + SLPC 2350 MHz Fix
#
# 1) SLPC 2350 MHz (xgGtMin + debug.xegfx_gt_min/act) + Zero-Copy (xgFlip*)
#    destekli XeGfx.kext kurar (GPU 800 MHz -> 2350 MHz: ~3x daha hizli pencere
#    surukleme + ThinkBookPerf.app tam uyumlu!).
# 2) WindowServer-only NVMTLDriver (arena/desc-recycle) + Mesa ANV 0033
#    (SSBO/PTR push sadece WindowServer'da) kurar -> iconservicesagent, Dock,
#    Spotlight ve System Settings ikonlari %100 bozulmasiz cizilir.
# 3) Bozulmus ikon onbellegini ve iconservicesagent shader cache'ini temizler.
# 4) xegfx-autostart.sh icine hizli boost (1000 us / 1500 ms hold) yazar.
#
# Kullanim: sudo bash ~/ideapad-pro-5i-tahoe/scripts/xegfx-ikon-ve-slpc-fix.sh
# ==============================================================================
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo bash $0"; exit 1; }

USER_NAME="${SUDO_USER:-can}"
U="/Users/$USER_NAME"
HERE="$(cd "$(dirname "$0")" && pwd)"
EXT="/Library/Extensions"
D="/Library/XeGfx"
GB="/Library/GPUBundles/NVMTLDriver.bundle"
PL="$GB/Contents/MacOS/NVMTLDriver"
VK="/Library/GPUBundles/nvmtl/libvulkan_intel.dylib"
KC="/Library/KernelCollections/AuxiliaryKernelExtensions.kc"
KB="/System/Library/KernelCollections/BootKernelExtensions.kc"
KS="/System/Library/KernelCollections/SystemKernelExtensions.kc"
KARG=(--allow-missing-kdk)
[ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)

NEW_XE="$U/src/WTLIntelGfx-perf/out/XeGfx.kext"
NEW_PL="$U/src/XeGfx-build-perf/plugin/NVMTLDriver"
NEW_VK="$U/src/XeGfx-build-perf/mesa/libvulkan_intel.dylib"

if [ "${1:-}" = geri ]; then
  BK=$(ls -dt "$D"/slpc-ikon-backup-* 2>/dev/null | head -1 || true)
  [ -n "$BK" ] || { echo "HATA: Yedek bulunamadi ($D/slpc-ikon-backup-*)"; exit 1; }
  echo "Yedekten geri yukleniyor: $BK"
  [ -d "$BK/XeGfx.kext" ] && { rm -rf "$EXT/XeGfx.kext"; ditto "$BK/XeGfx.kext" "$EXT/XeGfx.kext"; }
  [ -f "$BK/NVMTLDriver" ] && { cp -p "$BK/NVMTLDriver" "$PL"; codesign -s - -f "$GB" >/dev/null 2>&1 || true; }
  [ -f "$BK/libvulkan_intel.dylib" ] && cp -p "$BK/libvulkan_intel.dylib" "$VK"
  [ -f "$BK/AuxiliaryKernelExtensions.kc" ] && cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"
  echo "✓ Geri yuklendi. Yeniden baslatin: sudo reboot"
  exit 0
fi

[ -f "$NEW_XE/Contents/MacOS/XeGfx" ] || { echo "HATA: $NEW_XE bulunamadi!"; exit 1; }
[ -f "$NEW_PL" ] || { echo "HATA: $NEW_PL bulunamadi!"; exit 1; }
[ -f "$NEW_VK" ] || { echo "HATA: $NEW_VK bulunamadi!"; exit 1; }

for sym in xegfx_gt_min xegfx_gt_act xgGtMin xgFlipInit xgFlipMap xgFlipUnmap mtl_guc_70.bin; do
  grep -a -q "$sym" "$NEW_XE/Contents/MacOS/XeGfx" || { echo "HATA: XeGfx.kext icinde $sym yok!"; exit 1; }
done
echo "✓ Yeni SLPC 2350MHz + Zero-Copy XeGfx.kext dogrulandi."

BK="$D/slpc-ikon-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp -p "$KC" "$BK/"
[ -d "$EXT/XeGfx.kext" ] && ditto "$EXT/XeGfx.kext" "$BK/XeGfx.kext"
cp -p "$PL" "$BK/NVMTLDriver"
cp -p "$VK" "$BK/libvulkan_intel.dylib"
echo "✓ Yedek alindi: $BK"

OLD_KEXTS=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}')

echo "=== [1/4] SLPC 2350 MHz XeGfx.kext kuruluyor & AuxKC derleniyor (~30-60 sn) ==="
rm -rf "$EXT/XeGfx.kext.new"
ditto --norsrc --noextattr "$NEW_XE" "$EXT/XeGfx.kext.new"
find "$EXT/XeGfx.kext.new" -name '._*' -delete
chown -R root:wheel "$EXT/XeGfx.kext.new"
chmod -R 755 "$EXT/XeGfx.kext.new"
rm -rf "$EXT/XeGfx.kext"
mv "$EXT/XeGfx.kext.new" "$EXT/XeGfx.kext"

NEW_KC="$KC.slpc-new"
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
echo "✓ AuxKC guncellendi."

echo "=== [2/4] Ikon bozulmasi giderilmis NVMTLDriver + Mesa ANV kuruluyor ==="
cp "$NEW_PL" "$PL.new" && chown root:wheel "$PL.new" && chmod 755 "$PL.new" && mv -f "$PL.new" "$PL"
xattr -cr "$GB" 2>/dev/null || true
codesign -s - -f "$GB" >/dev/null 2>&1 || true
cp "$NEW_VK" "$VK.new" && chown root:wheel "$VK.new" && chmod 755 "$VK.new" && mv -f "$VK.new" "$VK"
echo "✓ NVMTLDriver + libvulkan_intel.dylib (WindowServer-only optimizasyonlar) kuruldu."

echo "=== [3/4] Acilis servisi (hizli 2350 MHz SLPC boost) guncelleniyor ==="
cp "$HERE/xegfx-autostart.sh" "$D/xegfx-autostart.sh"
chown root:wheel "$D/xegfx-autostart.sh"
chmod 755 "$D/xegfx-autostart.sh"
rm -f "$D/autostart.disabled" "$D/autostart.inprogress"
touch "$D/akici" "$D/hz120"

echo "=== [4/4] Bozulmus ikon ve shader onbellekleri temizleniyor ==="
rm -rf /Library/Caches/com.apple.iconservices.store 2>/dev/null || true
rm -rf /var/folders/*/*/*/com.apple.iconservices* 2>/dev/null || true
rm -rf /var/folders/*/*/*/com.apple.iconservicesagent/nvmtl* 2>/dev/null || true
rm -rf /var/folders/*/*/*/com.apple.dock.iconcache 2>/dev/null || true
echo "✓ Ikon onbellekleri temizlendi (yeniden baslayinca tertemiz olusturulacak)."

echo ""
echo "======================================================================"
echo "✓ TAMAMLANDI! Simdi yeniden baslatin:  sudo reboot"
echo "  Acilinca dogrulama:"
echo "    bash ~/Downloads/IDEAPAD-120HZ-KIT/120HZ-DOGRULA.sh"
echo "    sysctl debug.xegfx_gt_act debug.xegfx_gt_min debug.nvaccel_iop_xe_boosts"
echo "======================================================================"
