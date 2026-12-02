#!/bin/bash
# Flip bekleme A/B: 15 sn BEKLEMELI (eski), 15 sn BEKLEMESIZ (yeni). Her biri sirasinda pencere surukleyin.
# Kullanim: sudo bash scripts/xegfx-ab2.sh
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
sysctl debug.nvaccel_iop_zc_nowait >/dev/null 2>&1 || { echo "Yeni surucu kurulu degil (zc_nowait yok). Once: sudo bash scripts/xegfx-hepsi.sh"; exit 1; }
LOG=/Users/${SUDO_USER:-mac}/xegfx-test-logs/ab2-$(date +%Y%m%d-%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
sysctl -w debug.nvaccel_iop_zcflip=1 >/dev/null
m() {
  a=$(sysctl -n debug.nvaccel_iop_ok); f=$(sysctl -n debug.nvaccel_iop_zc_fail)
  for i in 15 14 13 12 11 10 9 8 7 6 5 4 3 2 1; do printf '\r%s: %2d sn - PENCERE SURUKLEYIN ' "$1" $i; sleep 1; done
  echo; echo "$1: kare/sn $(( ($(sysctl -n debug.nvaccel_iop_ok)-a)/15 ))  fail +$(( $(sysctl -n debug.nvaccel_iop_zc_fail)-f ))"
}
sysctl -w debug.nvaccel_iop_zc_nowait=0 >/dev/null; sleep 1; m "BEKLEMELI "
sysctl -w debug.nvaccel_iop_zc_nowait=1 >/dev/null; sleep 1; m "BEKLEMESIZ"
read -r -p "Hangisi daha akiciydi? (e = eski/beklemeli, y = yeni/beklemesiz) " c
if [ "$c" = y ]; then echo "Beklemesiz birakildi."; else sysctl -w debug.nvaccel_iop_zc_nowait=0 >/dev/null; echo "Beklemeli birakildi."; fi
echo "Log: $LOG"
