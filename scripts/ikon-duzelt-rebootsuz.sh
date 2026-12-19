#!/bin/bash
# ==============================================================================
# REBOOTSUZ Ikon Duzeltici (3 sn — pencere ve oturum kapanmaz, reboot YOK!)
# 1) Tum 0015-0017 optimizasyonlarini yalnizca WindowServer ile sinirlayan
#    NVMTLDriver'i kurar.
# 2) nvmtl-allow.txt dosyasini sadece !WindowServer + !iconservicesagent yapar
#    (Dock, Spotlight, Finder, Sistem Ayarlari RenderBox hatasina dusmez).
# 3) Bozuk ikon onbellegini temizleyip yalnizca iconservicesagent + Dock +
#    Finder + Spotlight'i yeniler (WindowServer'a ve terminale dokunmaz!).
#
# Kullanim: sudo bash ~/ideapad-pro-5i-tahoe/scripts/ikon-duzelt-rebootsuz.sh
# ==============================================================================
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo bash $0"; exit 1; }

USER_NAME="${SUDO_USER:-can}"
U="/Users/$USER_NAME"
GB="/Library/GPUBundles/NVMTLDriver.bundle"
PL="$GB/Contents/MacOS/NVMTLDriver"
NEW_PL="$U/src/XeGfx-build-perf/plugin/NVMTLDriver"

[ -f "$NEW_PL" ] || { echo "HATA: $NEW_PL bulunamadi!"; exit 1; }

echo "→ [1/3] Temiz NVMTLDriver kuruluyor..."
cp "$NEW_PL" "$PL.new" && chown root:wheel "$PL.new" && chmod 755 "$PL.new" && mv -f "$PL.new" "$PL"
xattr -cr "$GB" 2>/dev/null || true
codesign -s - -f "$GB" >/dev/null 2>&1 || true

echo "→ [2/3] nvmtl-allow.txt guvenli & temiz moda aliniyor..."
cat > /Library/GPUBundles/nvmtl-allow.txt <<'ALLOW'
!WindowServer
!iconservicesagent
ALLOW
chmod 644 /Library/GPUBundles/nvmtl-allow.txt

echo "→ [3/3] Ikon onbellegi temizlenip Dock / Spotlight / iconservicesagent yenileniyor (REBOOT YOK)..."
killall iconservicesagent iconservicesd 2>/dev/null || true
sleep 1
rm -rf /Library/Caches/com.apple.iconservices.store 2>/dev/null || true
rm -rf /var/folders/*/*/*/com.apple.iconservices* 2>/dev/null || true
rm -rf /var/folders/*/*/*/com.apple.iconservicesagent/nvmtl* 2>/dev/null || true
rm -rf /var/folders/*/*/*/com.apple.dock.iconcache 2>/dev/null || true
killall iconservicesagent iconservicesd Dock Finder Spotlight 2>/dev/null || true

echo ""
echo "✓ BITTI (REBOOT GEREKMEZ)!"
echo "  5-10 saniye icinde Dock, Finder ve Applications ikonlari tertemiz gelecek."
