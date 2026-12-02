#!/bin/bash
# Flip teshisi: flip ACIKKEN WindowServer'in nerede takildigini (yigin izi) kaydeder, sonra flip'i KAPATIR.
# Calisirken (yaklasik 10 sn) bir pencereyi surukleyin. Kullanim: sudo bash scripts/xegfx-flip-teshis.sh
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
U=/Users/${SUDO_USER:-mac}; D=$U/xegfx-test-logs; mkdir -p "$D"; T=$(date +%Y%m%d-%H%M%S)
sysctl -w debug.nvaccel_iop_zcflip=1 >/dev/null; sleep 1
echo "Flip acik. 10 sn boyunca PENCERE SURUKLEYIN..."
a=$(sysctl -n debug.nvaccel_iop_ok)
spindump 6 10 -file "$D/ws-flip-$T.txt" -noProcessingWhileSampling >/dev/null 2>&1
kmutil showloaded --list-only 2>/dev/null | grep -iE "watchthelight|IOAccelerator|IOGraphics" > "$D/kexts-$T.txt"
b=$(sysctl -n debug.nvaccel_iop_ok)
sysctl -w debug.nvaccel_iop_zcflip=0 >/dev/null
echo "Flip acikken $(( b-a )) kare. Flip tekrar KAPATILDI."
/usr/bin/log show --last 30s --predicate 'sender CONTAINS "XeGfx" OR sender CONTAINS "IOSurface" OR sender CONTAINS "IOAccel"' > "$D/ws-flip-$T.log" 2>&1
chown "${SUDO_USER:-mac}" "$D/ws-flip-$T".* "$D/kexts-$T.txt"
echo "Kaydedildi: $D/ws-flip-$T.txt  - Claude'a 'bitti' yazin."
