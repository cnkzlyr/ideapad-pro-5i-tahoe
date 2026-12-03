#!/bin/bash
# Kare/sn neden 30'da kaliyor? (~25 sn, yeniden baslatma yok, her seyi geri alir)
#  - pencere surukleme sirasinda GPU'nun gercek frekansi (MHz) ve sinirlari
#  - yeni mod (WindowServer beklemez) 60 Hz'de ve 120 Hz'de kac kare/sn veriyor
# Kullanim: sudo bash scripts/xegfx-gpu-teshis.sh   (calisirken bir pencereyi durmadan surukleyin)
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
O=/Users/${SUDO_USER:-mac}/xegfx-test-logs/gpu-teshis-$(date +%Y%m%d-%H%M%S).txt; mkdir -p "$(dirname "$O")"
rd() { sysctl -w debug.nvaccel_mmio_addr=$1 >/dev/null; sysctl -x debug.nvaccel_mmio_win | sed 's/.*Dump:0x//' | cut -c1-8 | perl -ne 'print unpack("V",pack("H8",$_))'; }
mhz() { perl -e 'printf "%d", ($ARGV[0] & 0x1ff) * 50 / 3' "$1"; }
n() { sysctl -n "$1" 2>/dev/null || echo 0; }
olc() {   # 6 sn: kare/sn + o sirada GPU frekansi ornekleri
  local f0 t0 f1 t1 s=""
  f0=$(n debug.nvaccel_iop_ok); w0=$(n debug.nvaccel_surface_gpu_waits); t0=$(perl -MTime::HiRes=time -e 'print time')
  for _ in $(seq 1 24); do s="$s $(mhz "$(rd $((0xc60)))")"; sleep 0.25; done
  f1=$(n debug.nvaccel_iop_ok); w1=$(n debug.nvaccel_surface_gpu_waits); t1=$(perl -MTime::HiRes=time -e 'print time')
  perl -e 'printf "%.1f kare/sn", $ARGV[0]/($ARGV[2]-$ARGV[1])' $((f1-f0)) "$t0" "$t1"
  echo "  (bekleyen kare $((w1-w0)))  GPU MHz:$s"
}
cap=$(rd $((0x138000))); rpe=$(rd $((0x13800c)))
on0=$(n debug.nvaccel_surface_gpu_on); vt0=$(n debug.nvaccel_xe_vtotal)
echo "Bir pencereyi 25 sn boyunca durmadan surukleyin. 3 sn sonra basliyor."; sleep 3
{
echo "GPU siniri: en dusuk $(mhz $((cap >> 16))) MHz, verimli $(mhz "$rpe") MHz, en yuksek $(mhz "$cap") MHz"
sysctl -w debug.nvaccel_surface_gpu_on=0 >/dev/null; sleep 1
echo "Eski mod 60 Hz : $(olc)"
sysctl -w debug.nvaccel_surface_gpu_on=1 >/dev/null; sleep 2
echo "Yeni mod 60 Hz : $(olc)"
sysctl -w debug.nvaccel_xe_vtotal=1920 >/dev/null 2>&1; sleep 1
echo "Yeni mod 120 Hz: $(olc)"
echo "en uzun GPU beklemesi: $(n debug.nvaccel_surface_gpu_wait_max_us) us, 100 ms asimi: $(n debug.nvaccel_surface_gpu_timeouts)"
} 2>&1 | tee "$O"
sysctl -w debug.nvaccel_xe_vtotal="$vt0" >/dev/null 2>&1; sysctl -w debug.nvaccel_surface_gpu_on="$on0" >/dev/null
chown "${SUDO_USER:-mac}" "$O"; echo "Geri alindi. Kaydedildi: $O"
