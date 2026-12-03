#!/bin/bash
# WindowServer CPU teshisi (~12 sn, yeniden baslatma yok): yeni modda (WindowServer GPU'yu beklemez) pencere
# suruklenirken WindowServer'in zamanini nerede harcadigini (yigin izi) kaydeder, sonra eski moda doner.
# Kullanim: sudo bash scripts/xegfx-ws-teshis.sh   (calisirken bir pencereyi durmadan surukleyin)
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin"; exit 1; }
U=/Users/${SUDO_USER:-mac}; D=$U/xegfx-test-logs; mkdir -p "$D"; T=$(date +%Y%m%d-%H%M%S)
on0=$(sysctl -n debug.nvaccel_surface_gpu_on 2>/dev/null || echo 0)
echo "Bir pencereyi 12 sn boyunca durmadan surukleyin. 3 sn sonra basliyor."; sleep 3
sysctl -w debug.nvaccel_surface_gpu_on=1 >/dev/null; sleep 2
a=$(sysctl -n debug.nvaccel_iop_ok)
ps -o %cpu= -p "$(pgrep -x WindowServer | head -1)" > "$D/ws-cpu-$T.txt" &
spindump WindowServer 8 10 -file "$D/ws-cpu-$T.txt.spin" -noProcessingWhileSampling >/dev/null 2>&1
b=$(sysctl -n debug.nvaccel_iop_ok)
ps -o %cpu= -p "$(pgrep -x WindowServer | head -1)" >> "$D/ws-cpu-$T.txt"
sysctl -w debug.nvaccel_surface_gpu_on="$on0" >/dev/null
echo "8 sn'de $(( b-a )) kare. WindowServer CPU %: $(tr '\n' ' ' < "$D/ws-cpu-$T.txt")"
chown "${SUDO_USER:-mac}" "$D/ws-cpu-$T".*
echo "Eski moda donuldu. Kaydedildi: $D/ws-cpu-$T.txt.spin  - Claude'a 'bitti' yazin."
