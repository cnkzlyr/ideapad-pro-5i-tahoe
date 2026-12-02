#!/bin/bash
# Acilista otomatik GPU hizlandirmayi kurar / kaldirir. Yeniden baslatma ISTEMEZ, simdi WindowServer'a dokunmaz.
# Kur:    sudo bash scripts/xegfx-otomatik.sh
# Kaldir: sudo bash scripts/xegfx-otomatik.sh kaldir
set -eu
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
U=/Users/${SUDO_USER:-mac}
L=org.local.xegfx-autostart; P=/Library/LaunchDaemons/$L.plist; S=/Library/XeGfx/xegfx-autostart.sh
if [ "${1:-}" = kaldir ]; then
  launchctl bootout system "$P" 2>/dev/null || true; rm -f "$P" "$S"; echo "Otomatik baslatma kaldirildi."; exit 0
fi
mkdir -p /Library/XeGfx
cp "$(cd "$(dirname "$0")" && pwd)/xegfx-autostart.sh" "$S"; chown root:wheel "$S"; chmod 755 "$S"   # root'a ait kopya: kullanici degistiremez
cat > "$P" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$L</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$S</string></array>
  <key>RunAtLoad</key><true/>
  <key>LaunchOnlyOnce</key><true/>
</dict></plist>
EOF
chown root:wheel "$P"; chmod 644 "$P"
rm -f /Library/XeGfx/autostart.disabled /Library/XeGfx/autostart.inprogress
touch /Library/XeGfx/autostart.ok   # bundan sonraki panikler sayilir
launchctl bootout system "$P" 2>/dev/null || true
launchctl bootstrap system "$P"   # GPU zaten acik oldugu icin simdi bir sey yapmaz
sleep 2; tail -2 /Library/XeGfx/autostart.log
echo "Kuruldu. Bir sonraki acilistan itibaren GPU kendiliginden devreye girer:"
echo "  giris ekranindayken ~1-1.5 dk sonra ekran bir kez 2-3 sn kararir. Girisi o karardiktan sonra yapin."
echo "Kayit: /Library/XeGfx/autostart.log   Kaldirmak: sudo bash $0 kaldir"
