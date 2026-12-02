#!/bin/bash

# macOS Recovery (Kurtarma) Terminal'inde (-bash-3.2#) calistirilir.
# Setup Assistant siyah ekran / takilma durumunda:
#   1) Liquid Glass / saydamligi kapatir
#   2) Cevrimdisi yonetici hesabi (mac / 1234) olusturur
#   3) .AppleSetupDone olusturup Setup Assistant'i atlar

D="/Volumes/Macintosh HD - Data"
S="/Volumes/Macintosh HD"
DEF="$S/usr/bin/defaults"
DSCL="$S/usr/bin/dscl"
[ -x "$DEF" ] || DEF="defaults"
[ -x "$DSCL" ] || DSCL="dscl"

if [ ! -d "$D" ]; then
  echo "HATA: Macintosh HD - Data bulunamadi!"
  ls -la /Volumes
  exit 1
fi

DB="$D/private/var/db/dslocal/nodes/Default"
U="mac"
P="1234"

echo "[1/5] Liquid Glass ve saydamlik kapatiliyor..."
"$DEF" write "$D/Library/Preferences/.GlobalPreferences" com.apple.SwiftUI.DisableSolarium -bool YES
"$DEF" write "$D/Library/Preferences/com.apple.universalaccess" reduceTransparency -bool YES
"$DEF" write "$D/Library/Preferences/com.apple.universalaccess" reduceMotion -bool YES
chmod 644 "$D/Library/Preferences/.GlobalPreferences.plist" "$D/Library/Preferences/com.apple.universalaccess.plist" 2>/dev/null || true

echo "[2/5] Mevcut kullanicilar kontrol ediliyor..."
"$DSCL" -f "$DB" localonly -list /Local/Target/Users UniqueID || true

echo "[3/5] Kullanici ($U) olusturuluyor..."
"$DSCL" -f "$DB" localonly -create /Local/Target/Users/$U
"$DSCL" -f "$DB" localonly -create /Local/Target/Users/$U UserShell /bin/zsh
"$DSCL" -f "$DB" localonly -create /Local/Target/Users/$U RealName "Mac"
"$DSCL" -f "$DB" localonly -create /Local/Target/Users/$U UniqueID 501
"$DSCL" -f "$DB" localonly -create /Local/Target/Users/$U PrimaryGroupID 20
"$DSCL" -f "$DB" localonly -create /Local/Target/Users/$U NFSHomeDirectory "/Users/$U"
"$DSCL" -f "$DB" localonly -passwd /Local/Target/Users/$U "$P"
"$DSCL" -f "$DB" localonly -append /Local/Target/Groups/admin GroupMembership $U

echo "[4/5] Ev klasoru ve kullanici ayarlari yaziliyor..."
mkdir -p "$D/Users/$U/Library/Preferences"
"$DEF" write "$D/Users/$U/Library/Preferences/.GlobalPreferences" com.apple.SwiftUI.DisableSolarium -bool YES
"$DEF" write "$D/Users/$U/Library/Preferences/com.apple.universalaccess" reduceTransparency -bool YES
chown -R 501:20 "$D/Users/$U"

echo "[5/5] Setup Assistant atlaniyor (.AppleSetupDone)..."
touch "$D/private/var/db/.AppleSetupDone"

echo "--- DiagnosticReports ---"
ls -lt "$D/Library/Logs/DiagnosticReports" 2>/dev/null | head -n 10 || true

echo "========================================"
echo "BITTI! Kullanici: $U  |  Sifre: $P"
echo "Simdi 'reboot' yazip Enter yap."
echo "========================================"
