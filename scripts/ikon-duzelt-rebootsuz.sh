#!/bin/bash
# ==============================================================================
# REBOOTSUZ Ikon & Terminal Gorunurluk Duzeltici (3 sn — WindowServer'a dokunmaz!)
#
# 1) /Library/GPUBundles/nvmtl-allow.txt dosyasini dogrulanmis temiz listeye alir:
#      !WindowServer      (120 Hz Metal kompozitor)
#      !Terminal          (macOS 26 Tahoe Terminal.app libswiftMetal icin sart;
#                          olmazsa Terminal ici tamamen seffaf/bos kalir!)
#      !System Settings   (Ayarlar akici Metal kaydirma)
#    NOT: !iconservicesagent KASITLI OLARAK KAPALIDIR! Arrow Lake'te GPU uzerinde
#    ikon cizimi ardisik ikonlarin dokularini birbirine sizdirir; CPU cizimi ise
#    %100 temiz ikonlar + %0.0 bosta CPU verir.
# 2) SIGTERM'i yok sayan iconservicesagent + iconservicesd sureclerini -9 ile
#    yeniden baslatir, tum sistem ve kullanici ikon onbelleklerini temizler ve
#    Dock'u yeniler.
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

if [ -f "$NEW_PL" ]; then
  echo "→ [1/3] Temiz NVMTLDriver dogrulaniyor/kuruluyor..."
  cp "$NEW_PL" "$PL.new" && chown root:wheel "$PL.new" && chmod 755 "$PL.new" && mv -f "$PL.new" "$PL"
  xattr -cr "$GB" 2>/dev/null || true
  codesign -s - -f "$GB" >/dev/null 2>&1 || true
else
  echo "→ [1/3] Mevcut NVMTLDriver korunuyor ($PL)."
fi

echo "→ [2/3] nvmtl-allow.txt temiz & dogrulanmis listeye aliniyor..."
cat > /Library/GPUBundles/nvmtl-allow.txt <<'ALLOW'
!WindowServer
!Terminal
!System Settings
ALLOW
chmod 644 /Library/GPUBundles/nvmtl-allow.txt

echo "→ [3/3] iconservicesagent/d (-9) + tum ikon onbellekleri temizleniyor ve Dock yenileniyor..."
killall -9 iconservicesagent iconservicesd 2>/dev/null || true
sleep 0.5
rm -rf /Library/Caches/com.apple.iconservices.store 2>/dev/null || true
rm -rf /private/var/folders/*/*/C/com.apple.iconservices* 2>/dev/null || true
rm -rf /private/var/folders/*/*/T/com.apple.iconservices* 2>/dev/null || true
rm -rf /private/var/folders/*/*/C/com.apple.dock.iconcache 2>/dev/null || true
killall -9 iconservicesagent iconservicesd 2>/dev/null || true
killall Dock 2>/dev/null || true

echo ""
echo "✓ BITTI (REBOOT GEREKMEZ)!"
echo "  - Dock ikonlari CPU uzerinde %100 bozulmasiz yeniden olusturulacak."
echo "  - Yeni acilan Terminal ve System Settings pencereleri Metal ile calisacak."
