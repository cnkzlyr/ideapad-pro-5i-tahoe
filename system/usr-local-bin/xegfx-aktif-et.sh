#!/bin/bash
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo /usr/local/bin/xegfx-aktif-et.sh"; exit 1; }
exec > >(tee /tmp/xegfx-aktif-et.log) 2>&1

echo "→ [1/6] XeGfx kext yukleniyor..."
kmutil load -b org.watchthelight.XeGfx || true
sysctl -w debug.xegfx_wdog=30 >/dev/null 2>&1 || true

echo "→ [2/6] XeGfx asama 1-4 (probe, bus, i915/GuC)..."
sysctl -w debug.xegfx_stage=4
echo "   results: $(sysctl -n debug.xegfx_results 2>/dev/null || echo yok)"

echo "→ [3/6] XeGfx asama 5-6 (engine exec & store)..."
sysctl -w debug.xegfx_stage=6

echo "→ [4/6] XeGfx asama 7 (Metal accelerator claim)..."
sysctl -w debug.xegfx_stage=7

echo "→ [5/6] XeGfxAccel & XeGfxAGDC bekleniyor..."
for _ in 1 2 3 4 5 6; do
  sysctl debug.nvaccelfb >/dev/null 2>&1 && break
  sleep 1
done

sysctl -w debug.xegfx_agdc=1
AGDC_ST=0
for _ in 1 2 3 4 5; do
  AGDC_ST=$(sysctl -n debug.xegfx_agdc 2>/dev/null || echo 0)
  [ "$AGDC_ST" = "1" ] && break
  sleep 1
done
if [ "$AGDC_ST" != "1" ]; then
  echo "HATA: XeGfxAGDC acilamadi (debug.xegfx_agdc=$AGDC_ST)!"
  sysctl debug.xegfx_agdc debug.xegfx_agdc_k5 debug.xegfx_results 2>/dev/null || true
  echo "Ekran guvenligi icin WindowServer yeniden baslatilmadi. /tmp/xegfx-aktif-et.log dosyasini paylas."
  exit 1
fi

sysctl -w debug.xegfx_agdc_k5=1
sysctl -w debug.nvaccelfb=1
sleep 1
sysctl -w debug.nvaccelfb=3
sysctl -w debug.nvaccel_iop=1
nvram 7C436110-AB2A-4BBB-A880-FE41995C9F82:xeintelfb-starts=%00 2>/dev/null || true

PIPED=$(sysctl -n debug.nvaccel_heads_piped 2>/dev/null || echo 0)
if [ "${PIPED:-0}" = "0" ]; then
  echo "HATA: Display pipe baglanamadi (nvaccel_heads_piped=$PIPED)!"
  sysctl debug.nvaccelfb debug.nvaccel_heads_published debug.nvaccel_heads_piped debug.xegfx_agdc debug.xegfx_agdc_fbmap 2>/dev/null || true
  sysctl -b debug.xegfx_log 2>/dev/null | tail -n 25 || true
  echo "Ekran guvenligi icin WindowServer yeniden baslatilmadi. /tmp/xegfx-aktif-et.log dosyasini paylas."
  exit 1
fi

AL=/Library/GPUBundles/nvmtl-allow.txt
cat > "$AL" <<'ALLOW'
!WindowServer
!Terminal
!Finder
!Dock
!System Settings
!Safari
ALLOW
chmod 644 "$AL"

# 90 sn Crash-Loop Korumasi: WindowServer >2 kez cokerse otomatik yazilimsal moda geri doner
cat > /tmp/xegfx-ws-guard.sh <<'GUARD'
#!/bin/bash
AL=/Library/GPUBundles/nvmtl-allow.txt
last=$(pgrep -x WindowServer | head -1)
starts=0
for _ in $(seq 1 90); do
  sleep 1
  now=$(pgrep -x WindowServer | head -1)
  if [ -n "$now" ] && [ "$now" != "$last" ]; then
    starts=$((starts + 1))
    last=$now
  fi
  if [ $starts -gt 2 ]; then
    printf '# crash-loop guard\n-WindowServer\n' > "$AL"
    exit 0
  fi
done
GUARD
nohup bash /tmp/xegfx-ws-guard.sh >/dev/null 2>&1 </dev/null &
disown || true

echo "✓ [6/6] Metal GPU hazir (piped=$PIPED)! Seffafliklar aciliyor ve WindowServer yeniden baslatiliyor..."
if [ -n "${SUDO_USER:-}" ]; then
  sudo -u "$SUDO_USER" defaults write -g com.apple.SwiftUI.DisableSolarium -bool NO || true
  sudo -u "$SUDO_USER" defaults write com.apple.universalaccess reduceTransparency -bool NO || true
  sudo -u "$SUDO_USER" defaults write com.apple.universalaccess reduceMotion -bool NO || true
fi
sleep 2
sync
old=$(pgrep -x WindowServer | head -1)
killall WindowServer || true
sleep 4
[ "$(pgrep -x WindowServer | head -1)" != "$old" ] || launchctl kickstart -k system/com.apple.WindowServer || true
