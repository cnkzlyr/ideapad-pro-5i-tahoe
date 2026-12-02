#!/bin/bash
# Flip A/B testi: 15 sn flip ACIK, 15 sn flip KAPALI. Her biri sirasinda pencereleri surukleyin / sayfayi kaydirin.
# Sonunda hangisi daha akici diye ekrana sorar ve tercihinizi uygular.
# Kullanim: sudo bash scripts/xegfx-ab.sh
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
LOG=/Users/${SUDO_USER:-mac}/xegfx-test-logs/ab-$(date +%Y%m%d-%H%M%S).log
exec > >(tee -a "$LOG") 2>&1
m() {  # $1=etiket
  a=$(sysctl -n debug.nvaccel_iop_ok); v=$(sysctl -n debug.nvaccel_iop_vbl_miss); z=$(sysctl -n debug.nvaccel_iop_zc_latch_miss)
  for i in 15 14 13 12 11 10 9 8 7 6 5 4 3 2 1; do printf '\r%s: %2d sn - PENCERE SURUKLEYIN / KAYDIRIN ' "$1" $i; sleep 1; done
  b=$(sysctl -n debug.nvaccel_iop_ok)
  echo; echo "$1: kare/sn $(( (b-a)/15 ))  vbl_miss +$(( $(sysctl -n debug.nvaccel_iop_vbl_miss)-v ))  latch_miss +$(( $(sysctl -n debug.nvaccel_iop_zc_latch_miss)-z ))  copy_us $(sysctl -n debug.nvaccel_iop_copy_us)"
}
sysctl -w debug.nvaccel_iop_zcflip=1 >/dev/null; sleep 1; m "FLIP ACIK "
sysctl -w debug.nvaccel_iop_zcflip=0 >/dev/null; sleep 1; m "FLIP KAPALI"
read -r -p "Hangisi daha akiciydi? (a = acik, k = kapali) " c
if [ "$c" = a ]; then sysctl -w debug.nvaccel_iop_zcflip=1 >/dev/null; echo "Flip ACIK birakildi."; else echo "Flip KAPALI birakildi."; fi
echo "Log: $LOG"
