#!/bin/bash
# ==============================================================================
# IdeaPad Pro 5i Tahoe — Canlı Sürükleme Sırasında WindowServer CPU + NVMTL Profili
# Salt okunur, reboot gerektirmez (~8 sn).
# ==============================================================================
set -uo pipefail

[ "$(id -u)" = 0 ] || { echo "Başına sudo ekleyin: sudo bash $0"; exit 1; }
USER_NAME="${SUDO_USER:-$(stat -f %Su /dev/console 2>/dev/null || echo mac)}"
U=$(dscl . -read "/Users/$USER_NAME" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
[ -n "$U" ] || U="/Users/$USER_NAME"
OUT="$U/xegfx-test-logs/profil-cpu-$(date +%Y%m%d-%H%M%S).txt"
mkdir -p "$U/xegfx-test-logs"
n() { sysctl -n "$1" 2>/dev/null || echo "N/A"; }

WS_PID=$(pgrep -x WindowServer | head -1 || true)
echo "Canlı profil (~8 sn). 3 saniye içinde bir pencereyi 6 sn DURMADAN sürükleyin!" >&2
echo "3..." >&2; sleep 1; echo "2..." >&2; sleep 1; echo "1..." >&2; sleep 1
echo ">>> ŞİMDİ 6 SANİYE BOYUNCA BİR PENCEREYİ DURMADAN SÜRÜKLEYİN! <<<" >&2

{
  echo "========================================================================"
  echo "IdeaPad Pro 5i Tahoe — Canlı Sürükleme CPU + NVMTL Profili"
  echo "Tarih: $(date) | WindowServer PID: ${WS_PID:-yok}"
  echo "========================================================================"

  f0=$(n debug.nvaccel_iop_ok); [ "$f0" = "N/A" ] && f0=0
  m0=$(n debug.nvaccel_surface_gpu_marks); [ "$m0" = "N/A" ] && m0=0
  t0=$(perl -MTime::HiRes=time -e 'print time')

  # SÜRÜKLEME SIRASINDA (tam %99 CPU anında!) 3 sn WindowServer stack sample al
  SFILE="/tmp/ws-drag-sample.txt"
  rm -f "$SFILE"
  if [ -n "$WS_PID" ]; then
    ( sleep 1; sample "$WS_PID" 3 -file "$SFILE" >/dev/null 2>&1 ) &
    SPID=$!
  fi

  cpu=""
  cur_samples=""
  rdmmio() {
    sysctl -w debug.nvaccel_mmio_addr="$1" >/dev/null 2>&1 || return 1
    sysctl -n debug.nvaccel_mmio_val 2>/dev/null || echo "?"
  }
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -n "$WS_PID" ] && cpu="$cpu $(ps -o %cpu= -p "$WS_PID" 2>/dev/null | tr -d ' ')"
    if sysctl debug.nvaccel_mmio_addr >/dev/null 2>&1; then
      cur_samples="$cur_samples $(rdmmio $((0x70080)))@$(rdmmio $((0x70088)))"
    fi
    sleep 0.5
  done
  [ -n "${SPID:-}" ] && wait "$SPID" 2>/dev/null || true

  t1=$(perl -MTime::HiRes=time -e 'print time')
  f1=$(n debug.nvaccel_iop_ok); [ "$f1" = "N/A" ] && f1=0
  m1=$(n debug.nvaccel_surface_gpu_marks); [ "$m1" = "N/A" ] && m1=0
  dt=$(perl -e 'printf "%.3f", $ARGV[1]-$ARGV[0]' "$t0" "$t1")
  fps=$(perl -e 'printf "%.1f", $ARGV[0]/$ARGV[1]' $((f1-f0)) "$dt")

  echo ""
  echo "=== 1. SÜRÜKLEME & DONANIM İMLECİ ÖLÇÜMÜ ==="
  echo "  FPS   : ${fps} kare/sn (flips=$((f1-f0)), marks=$((m1-m0)) / ${dt}s)"
  echo "  stats : $(n debug.nvaccel_iop_xe_stats)"
  echo "  WS CPU:${cpu}"
  echo "  GT MHz: act=$(n debug.xegfx_gt_act) min=$(n debug.xegfx_gt_min)"
  echo "  HW Cur (CUR_CTL@CUR_POS):${cur_samples}"

  echo ""
  echo "=== 2. WINDOWSERVER SICAK FONKSİYONLAR (SÜRÜKLEME ANINDA 3 SN SAMPLE) ==="
  if [ -f "$SFILE" ]; then
    grep -E "Sort by top of stack" -A 35 "$SFILE" 2>/dev/null || true
    echo ""
    echo "=== 3. EN YÜKLÜ İŞ PARÇACIKLARI (NVMTL / ANV / SkyLight / QuartzCore çağrı yığını) ==="
    awk '
      /^    [0-9]+ Thread_/ {
        if (keep) print buf;
        buf = $0 "\n"; keep = 0; lines = 1; next;
      }
      lines > 0 && lines < 45 {
        buf = buf $0 "\n"; lines++;
        if ($0 ~ /NVMTL|nvmtl|anv_|vkQueue|vkCmd|vkCreate|vkAllocate|IOSurface|SkyLight|QuartzCore|CA::OGL|CGS|CoreDisplay/) keep = 1;
      }
      END { if (keep) print buf; }
    ' "$SFILE" | head -n 140
    rm -f "$SFILE"
  else
    echo "  (sample dosyası alınamadı)"
  fi

  echo ""
  echo "=== 4. WINDOWSERVER NVMTL SYSLOG (--info --debug) ==="
  log show --last 30m --info --debug --style compact --predicate 'process == "WindowServer" AND eventMessage CONTAINS "NVMTL"' 2>/dev/null \
    | grep -E "opt-shadow|own pages|selector 13|HIGH|surface-in|surface-out|frame completion|refused|FAILED|buffer texture" \
    | tail -n 40 || true
  if [ -f /tmp/nvmtl.log ]; then
    echo "--- /tmp/nvmtl.log ---"
    grep -E "opt-shadow|own pages|selector 13|HIGH|surface-in|surface-out" /tmp/nvmtl.log 2>/dev/null | tail -n 20 || true
  fi
} | tee "$OUT"

chown "$USER_NAME" "$OUT" 2>/dev/null || true
echo ""
echo "Profil kaydedildi: $OUT"
