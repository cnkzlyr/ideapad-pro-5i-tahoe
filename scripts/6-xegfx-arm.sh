#!/bin/bash
# XeGfx stage 7 SONRASI: AGDC + display pipe + arming, ardindan WindowServer'i Intel GPU'da baslatir.
# xegfx-aktif-et.sh'nin [5/6]-[6/6] kismi; asamalari TEKRARLAMAZ (once 5-xegfx-test.sh ile stage 7'ye gelin).
# Kullanim: sudo bash scripts/6-xegfx-arm.sh
set -u
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin"; exit 1; }
LOG="/Users/${SUDO_USER:-mac}/xegfx-test-logs/arm-$(date +%Y%m%d-%H%M%S).log"; mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1
echo "Log: $LOG"

st=$(sysctl -n debug.xegfx_stage 2>/dev/null || echo 0)
[ "$st" = 7 ] || { echo "HATA: debug.xegfx_stage=$st (7 olmali). Once 5-xegfx-test.sh calistirin."; exit 1; }
sysctl debug.nvaccelfb >/dev/null 2>&1 || echo "UYARI: debug.nvaccelfb kullanici alanindan gorunmuyor, yine de deneniyor."

echo "→ AGDC aciliyor (display pipe icin)"
sysctl -w debug.xegfx_agdc=1
AGDC=0; for _ in 1 2 3 4 5; do AGDC=$(sysctl -n debug.xegfx_agdc 2>/dev/null || echo 0); [ "$AGDC" = 1 ] && break; sleep 1; done
[ "$AGDC" = 1 ] || { echo "HATA: XeGfxAGDC acilamadi ($AGDC). WindowServer'a dokunulmadi."; sysctl -a | grep xegfx_agdc; exit 1; }

echo "→ Arming: agdc_k5=1, nvaccelfb=1 -> 3, nvaccel_iop=1"
sysctl -w debug.xegfx_agdc_k5=1
sysctl -w debug.nvaccelfb=1 || { echo "HATA: debug.nvaccelfb yazilamadi. WindowServer'a dokunulmadi."; exit 1; }
sleep 1
sysctl -w debug.nvaccelfb=3
sysctl -w debug.nvaccel_iop=1 || true

PIPED=$(sysctl -n debug.nvaccel_heads_piped 2>/dev/null || echo 0)
echo "nvaccel_heads_piped=$PIPED"
sysctl debug.nvaccelfb debug.nvaccel_heads_published debug.nvaccel_heads_piped debug.xegfx_agdc debug.xegfx_agdc_fbmap 2>&1
if [ "${PIPED:-0}" = 0 ]; then
  echo "HATA: display pipe baglanmadi. Ekran guvenligi icin WindowServer yeniden BASLATILMADI."
  exit 1
fi

read -r -p "Pipe hazir. WindowServer Intel GPU'da yeniden baslatilsin mi? (oturum kapanir) (e/h) " a
[ "$a" = e ] || exit 0

# Crash-loop korumasi: 90 sn icinde WindowServer 2'den fazla cokerse yazilimsal moda don
AL=/Library/GPUBundles/nvmtl-allow.txt; cp -p "$AL" "$AL.bak-arm" 2>/dev/null || true
cat > /tmp/xegfx-ws-guard.sh <<'GUARD'
#!/bin/bash
AL=/Library/GPUBundles/nvmtl-allow.txt
last=$(pgrep -x WindowServer | head -1); starts=0
for _ in $(seq 1 90); do
  sleep 1; now=$(pgrep -x WindowServer | head -1)
  if [ -n "$now" ] && [ "$now" != "$last" ]; then starts=$((starts+1)); last=$now; fi
  if [ $starts -gt 2 ]; then printf '# crash-loop guard\n-WindowServer\n' > "$AL"; echo "guard tetiklendi $(date)" >> /tmp/xegfx-ws-guard.log; exit 0; fi
done
GUARD
nohup bash /tmp/xegfx-ws-guard.sh >/dev/null 2>&1 </dev/null & disown || true

sync; sleep 1
old=$(pgrep -x WindowServer | head -1)
killall -9 WindowServer || true
sleep 4
[ "$(pgrep -x WindowServer | head -1)" != "$old" ] || launchctl kickstart -k system/com.apple.WindowServer || true
