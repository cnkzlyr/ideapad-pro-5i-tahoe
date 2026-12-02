#!/bin/bash
# Metal plugin (NVMTLDriver) guncelleme: upstream 137618a (texture barrier snapshot duzeltmesi).
# Yalnizca bundle icindeki ikili degisir; Info.plist, air-runtime ve kextler/AuxKC'ye DOKUNULMAZ. Yeniden derleme yok.
# Kullanim:  sudo bash scripts/6a-plugin-guncelle.sh          (kur)
#            sudo bash scripts/6a-plugin-guncelle.sh geri     (eski surume don)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin"; exit 1; }
U=/Users/${SUDO_USER:-mac}
B=/Library/GPUBundles/NVMTLDriver.bundle/Contents/MacOS
NEW=$U/src/XeGfx-build-new/plugin/NVMTLDriver
BK=/Library/GPUBundles/NVMTLDriver.0.0.48-oncesi

if [ "${1:-}" = geri ]; then
  [ -f "$BK" ] || { echo "Yedek yok: $BK"; exit 1; }
  cp -p "$BK" "$B/NVMTLDriver"
  codesign -s - -f /Library/GPUBundles/NVMTLDriver.bundle >/dev/null
  echo "Eski plugin geri yuklendi."; exit 0
fi

[ -f "$NEW" ] || { echo "Yeni derleme yok: $NEW"; exit 1; }
[ -f "$BK" ] || cp -p "$B/NVMTLDriver" "$BK"
echo "Yedek: $BK"
cp "$NEW" "$B/NVMTLDriver.new"
chown root:wheel "$B/NVMTLDriver.new"; chmod 755 "$B/NVMTLDriver.new"
mv -f "$B/NVMTLDriver.new" "$B/NVMTLDriver"
xattr -cr /Library/GPUBundles/NVMTLDriver.bundle
codesign -s - -f /Library/GPUBundles/NVMTLDriver.bundle >/dev/null
codesign -v /Library/GPUBundles/NVMTLDriver.bundle && echo "Imza OK"
[ "$(strings "$B/NVMTLDriver" | grep -c 'self-read snapshot refreshed')" -gt 0 ] && echo "Yeni plugin kurulu (barrier duzeltmesi var)."
echo "Yeniden baslatma gerekmez: plugin, Metal'i acan bir sonraki surecte yuklenir."
