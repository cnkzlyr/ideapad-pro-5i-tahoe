#!/bin/bash
# Acilista otomatik GPU hizlandirma (LaunchDaemon calistirir, root). Kurulum: xegfx-otomatik.sh
# Guvenlik:
#  - Asamalar sirasinda bir isaret dosyasi tutulur. Mac bu sirada panik yapip yeniden acilirsa isaret kalir,
#    sonraki acilista otomatik baslatma KENDINI KAPATIR (acilis dongusu olmaz).
#  - Son basarili baslatmadan sonra bir kernel paniği raporu varsa yine kendini kapatir.
#  - Yeniden acmak icin: sudo rm /Library/XeGfx/autostart.disabled
#  - Hicbir kurulum ya da yeniden baslatma yapmaz.
D=/Library/XeGfx; mkdir -p "$D"
exec >>"$D/autostart.log" 2>&1
echo "=== $(date)"
[ -f "$D/autostart.disabled" ] && { echo "kapali (autostart.disabled var)"; exit 0; }
if [ -f "$D/autostart.inprogress" ]; then
  echo "onceki deneme bitmedi (panik?) -> otomatik baslatma kapatildi"
  mv -f "$D/autostart.inprogress" "$D/autostart.failed"; touch "$D/autostart.disabled"; exit 0
fi
if [ -f "$D/autostart.ok" ] && [ -n "$(find /Library/Logs/DiagnosticReports -name 'Kernel-*.panic' -newer "$D/autostart.ok" 2>/dev/null | head -1)" ]; then
  echo "son basaridan sonra kernel paniği var -> otomatik baslatma kapatildi"; touch "$D/autostart.disabled"; exit 0
fi
if [ "$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)" -gt 0 ]; then echo "zaten GPU'da"; exit 0; fi

for _ in $(seq 1 90); do pgrep -x WindowServer >/dev/null && break; sleep 1; done
sleep 10
touch "$D/autostart.inprogress"; sync

kmutil showloaded --list-only 2>/dev/null | grep -q 'org.watchthelight.XeGfx ' || kmutil load -b org.watchthelight.XeGfx || { echo "yuklenemedi"; rm -f "$D/autostart.inprogress"; exit 1; }
sysctl -w debug.xegfx_wdog=60 >/dev/null 2>&1 || true
cur=$(sysctl -n debug.xegfx_stage 2>/dev/null || echo 0)
for s in 1 2 3 4 5 6 7; do
  [ "$cur" -ge "$s" ] 2>/dev/null && continue
  sync; sysctl -w debug.xegfx_stage=$s >/dev/null || { echo "asama $s hata"; rm -f "$D/autostart.inprogress"; touch "$D/autostart.disabled"; exit 1; }
  sleep 2
done
[ "$(sysctl -n debug.xegfx_stage)" = 7 ] || { echo "asama 7 yok"; rm -f "$D/autostart.inprogress"; exit 1; }
echo "asamalar tamam"

sysctl -w debug.xegfx_agdc=1 >/dev/null
A=0; for _ in 1 2 3 4 5; do A=$(sysctl -n debug.xegfx_agdc 2>/dev/null || echo 0); [ "$A" = 1 ] && break; sleep 1; done
[ "$A" = 1 ] || { echo "AGDC acilamadi"; rm -f "$D/autostart.inprogress"; exit 1; }
sysctl -w debug.xegfx_agdc_k5=1 >/dev/null
sysctl -w debug.xegfx_agdc_k5_bgra=1 debug.xegfx_agdc_k5_colour=1 >/dev/null 2>&1 || true
sysctl -w debug.nvaccelfb=1 >/dev/null || { echo "nvaccelfb yazilamadi"; rm -f "$D/autostart.inprogress"; exit 1; }
sleep 1; sysctl -w debug.nvaccelfb=3 >/dev/null; sysctl -w debug.nvaccel_iop=1 >/dev/null || true
[ "$(sysctl -n debug.nvaccel_heads_piped 2>/dev/null || echo 0)" != 0 ] || { echo "pipe yok"; rm -f "$D/autostart.inprogress"; exit 1; }
sysctl -w debug.nvaccel_iop_zcflip=1 debug.nvaccel_iop_zc_nowait=1 debug.nvaccel_iop_zc_cache=1 >/dev/null 2>&1 || true
sysctl -w debug.nvaccel_iop_xe_async=1 debug.nvaccel_iop_xe_async_latch=1 debug.nvaccel_iop_xe_boost_us=1000 debug.nvaccel_iop_xe_boost_hold_ms=1500 >/dev/null 2>&1 || true
# akici mod (WindowServer GPU'yu beklemez, flip ayri is parcaciginda): yalniz onaylandiysa
if [ -f "$D/akici" ]; then sysctl -w debug.nvaccel_surface_gpu_on=1 >/dev/null 2>&1 && echo "akici mod"
else sysctl -w debug.nvaccel_surface_gpu_on=0 >/dev/null 2>&1 || true; fi
# riskli kisim (asamalar) bitti: bundan sonraki bir yeniden baslatma panik sayilmasin
rm -f "$D/autostart.inprogress"; touch "$D/autostart.ok"; sync

AL=/Library/GPUBundles/nvmtl-allow.txt; cp -p "$AL" "$AL.bak-arm" 2>/dev/null || true
old=$(pgrep -x WindowServer | head -1)
echo "WindowServer yeniden baslatiliyor"; sync
killall -9 WindowServer || true
sleep 4
[ "$(pgrep -x WindowServer | head -1)" != "$old" ] || launchctl kickstart -k system/com.apple.WindowServer || true

# 90 sn izle: WindowServer 2'den fazla cokerse flip'i kapat, WindowServer'i yazilimsal moda al
last=$(pgrep -x WindowServer | head -1); starts=0
for _ in $(seq 1 90); do
  sleep 1; now=$(pgrep -x WindowServer | head -1)
  if [ -n "$now" ] && [ "$now" != "$last" ]; then starts=$((starts+1)); last=$now; fi
  if [ $starts -gt 2 ]; then
    sysctl -w debug.nvaccel_iop_zcflip=0 >/dev/null; printf '# crash-loop guard\n-WindowServer\n' > "$AL"
    echo "WindowServer coktu -> yazilimsal mod, otomatik baslatma kapatildi"; touch "$D/autostart.disabled"; rm -f "$D/autostart.inprogress"; exit 1
  fi
done
rm -f "$D/autostart.inprogress"; touch "$D/autostart.ok"
[ -f "$D/hz120" ] && sysctl -w debug.nvaccel_xe_vtotal=1920 >/dev/null 2>&1 && echo "120 Hz"
echo "tamam: $(sysctl -n debug.nvaccel_iop_ok) kare, flip $(sysctl -n debug.nvaccel_iop_zcflip), stats: $(sysctl -n debug.nvaccel_iop_xe_stats 2>/dev/null || echo n/a)"
