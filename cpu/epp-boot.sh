#!/bin/bash
# Her açılışta (launchd, org.local.ideapad-epp): IdeaPadEPP'yi yükler ve XCPM HWP düzeltmesini açar.
# Koruma: uygulama öncesi epp.pending yazılır, 30 sn sonra silinir. Bir açılışta yarıda kalırsa
# (donma/panik) sonraki açılışta servis kendini kapatır (epp.disabled). Tekrar açmak: sudo rm /Library/XeGfx/epp.disabled
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
D=/Library/XeGfx
exec >> "$D/epp-boot.log" 2>&1
echo "=== $(date) ==="
[ -f "$D/epp.disabled" ] && { echo "devre dışı ($D/epp.disabled)"; exit 0; }
if [ -f "$D/epp.pending" ]; then
  echo "UYARI: önceki açılışta uygulama tamamlanmadı -> otomatik devre dışı bırakıldı"
  rm -f "$D/epp.pending"; touch "$D/epp.disabled"; sync; exit 0
fi
read -r UUID FLAG PF INSN < "$D/epp-kaddr.txt" 2>/dev/null || { echo "epp-kaddr.txt yok"; exit 0; }
CUR=$(sysctl -n kern.uuid)
[ "$UUID" = "$CUR" ] || { echo "çekirdek değişmiş ($CUR != $UUID): macOS güncellenmiş olabilir; sudo bash cpu/epp-kur.sh adres"; exit 0; }
sleep 60                                         # masaüstü, XeGfx ve XCPM otursun
touch "$D/epp.pending"; sync
kmutil load -b org.local.IdeaPadEPP 2>&1 | tail -2
sysctl -n debug.ideapad_epp_info >/dev/null 2>&1 || { echo "kext yüklenemedi"; rm -f "$D/epp.pending"; exit 0; }
sysctl -w debug.ideapad_epp_kaddr="$FLAG $PF $INSN" || { echo "adres doğrulanamadı, hiçbir şey yazılmadı"; rm -f "$D/epp.pending"; exit 0; }
EPP=$(cat "$D/epp.value" 2>/dev/null || echo 32)
sysctl -w debug.ideapad_epp_epp="$EPP"
sysctl -w debug.ideapad_epp_hwp=1
sleep 30
rm -f "$D/epp.pending"; sync
sysctl -n debug.ideapad_epp_info | head -4
echo "tamam"
