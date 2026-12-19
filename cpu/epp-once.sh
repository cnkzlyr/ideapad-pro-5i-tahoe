#!/bin/bash
# Açılışta bir kez çalışır (launchd). İlk iş kendini kaldırır. Kalıcı servisin düzeltmeyi açmasını bekler,
# sonra DÜZELTMELİ ve DÜZELTMESİZ (XCPM) CPU ölçümünü alır, sonunda düzeltmeyi açık bırakır.
USER_NAME="${1:-can}"; U="/Users/$USER_NAME"
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
rm -f /Library/LaunchDaemons/org.local.ideapad-epp-once.plist; sync
OUT="$U/xegfx-test-logs/epp-test-$(date +%Y%m%d-%H%M%S).txt"
mkdir -p "$U/xegfx-test-logs"
exec > "$OUT" 2>&1
chown "$USER_NAME" "$OUT"
echo "=== IdeaPadEPP 1.1 tek seferlik test $(date) ==="
for i in $(seq 1 60); do
  [ "$(sysctl -n debug.ideapad_epp_hwp 2>/dev/null)" = 1 ] && break
  sleep 5
done
echo "--- açılış servisi günlüğü ---"; tail -12 /Library/XeGfx/epp-boot.log
[ "$(sysctl -n debug.ideapad_epp_hwp 2>/dev/null)" = 1 ] || { echo "düzeltme açılmadı, test iptal"; exit 1; }
sleep 20
sysctl -n debug.ideapad_epp_info
echo; echo "######## DÜZELTMELİ (XCPM HWP kapalı, EPP $(sysctl -n debug.ideapad_epp_epp)) ########"; sync
SUDO_USER="$USER_NAME" bash /Library/XeGfx/cpu-frekans-teshis.sh 2>&1 | grep -vE 'Kaydedildi'
sysctl -n debug.ideapad_epp_info
echo; echo "--- düzeltme geçici olarak kapatılıyor ---"
sysctl -w debug.ideapad_epp_hwp=0; sleep 5
echo; echo "######## DÜZELTMESİZ (XCPM varsayılanı) ########"; sync
SUDO_USER="$USER_NAME" bash /Library/XeGfx/cpu-frekans-teshis.sh 2>&1 | grep -vE 'Kaydedildi'
sysctl -n debug.ideapad_epp_info | head -6
echo; echo "--- düzeltme yeniden açılıyor ---"
sysctl -w debug.ideapad_epp_hwp=1; sleep 2
sysctl -n debug.ideapad_epp_info | head -6
echo "=== BİTTİ $(date) ==="
chown "$USER_NAME" "$U"/xegfx-test-logs/cpu-teshis-* 2>/dev/null
