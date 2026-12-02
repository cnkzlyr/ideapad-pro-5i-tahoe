#!/bin/bash
# ==============================================================================
# IdeaPad Pro 5i Tahoe — Derin GPU / WindowServer / Pass-Time / Latch Profili
# Salt okunur + geçici A/B testi (sistem dosyası değiştirmez, reboot gerekmez).
# ==============================================================================
set -uo pipefail

[ "$(id -u)" = 0 ] || { echo "Başına sudo ekleyin: sudo bash $0"; exit 1; }
USER_NAME="${SUDO_USER:-$(stat -f %Su /dev/console 2>/dev/null || echo mac)}"
U=$(dscl . -read "/Users/$USER_NAME" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
[ -n "$U" ] || U="/Users/$USER_NAME"
OUT="$U/xegfx-test-logs/profil-$(date +%Y%m%d-%H%M%S).txt"
mkdir -p "$U/xegfx-test-logs"
n() { sysctl -n "$1" 2>/dev/null || echo "N/A"; }

echo "Derin profil başlıyor (~12 sn). İstendiğinde bir pencereyi 10 sn sürükleyin." >&2

{
  echo "========================================================================"
  echo "IdeaPad Pro 5i Tahoe — Derin GPU / Pass-Time / Latch Profili"
  echo "Tarih: $(date)"
  echo "========================================================================"

  WS_PID=$(pgrep -x WindowServer | head -1 || true)
  echo "WindowServer PID: ${WS_PID:-yok}"

  echo ""
  echo "=== 1. WINDOWSERVER NVMTL LOGLARI (opt-shadow / HIGH_KHR / selector 13 / own pages / surface-in) ==="
  log show --last 30m --style compact --predicate 'process == "WindowServer" AND eventMessage CONTAINS "NVMTL:"' 2>/dev/null \
    | grep -E "opt-shadow|own pages|selector 13|HIGH|surface-in|surface-out|frame completion|Tile4|format|refused|FAILED|buffer texture" \
    | tail -n 50 || true
  if [ -f /tmp/nvmtl.log ]; then
    echo "--- /tmp/nvmtl.log (son 25 ilgili satır) ---"
    grep -E "opt-shadow|own pages|selector 13|HIGH|surface-in|surface-out|frame completion|refused|FAILED" /tmp/nvmtl.log 2>/dev/null | tail -n 25 || true
  fi

  echo ""
  echo "=== 2. A/B LATCH TESTİ + GPU PASS-TIME PROFİLİ (10 sn pencere sürükleyin) ==="
  # Önce eski passtime loglarını temizle ve yeni 400 pass ölçümünü kur
  find /private/var/folders /tmp -maxdepth 4 -name "nvmtl-passtime-*.log" -delete 2>/dev/null || true
  touch /tmp/nvmtl-passtime-request
  chmod 666 /tmp/nvmtl-passtime-request 2>/dev/null || true

  echo ">>> ŞİMDİ 10 SANİYE BOYUNCA BİR PENCEREYİ (Finder/Safari vb.) DURMADAN SÜRÜKLEYİN! <<<" >&2
  sleep 1

  olc_ab() {
    local label=$1 latch=$2 f0 f1 m0 m1 t0 t1 dt fps cpu
    sysctl -w debug.nvaccel_iop_xe_async_latch="$latch" >/dev/null 2>&1 || true
    sleep 0.4
    f0=$(n debug.nvaccel_iop_ok); [ "$f0" = "N/A" ] && f0=0
    m0=$(n debug.nvaccel_surface_gpu_marks); [ "$m0" = "N/A" ] && m0=0
    t0=$(perl -MTime::HiRes=time -e 'print time')
    cpu=""
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      [ -n "$WS_PID" ] && cpu="$cpu $(ps -o %cpu= -p "$WS_PID" 2>/dev/null | tr -d ' ')"
      sleep 0.5
    done
    t1=$(perl -MTime::HiRes=time -e 'print time')
    f1=$(n debug.nvaccel_iop_ok); [ "$f1" = "N/A" ] && f1=0
    m1=$(n debug.nvaccel_surface_gpu_marks); [ "$m1" = "N/A" ] && m1=0
    dt=$(perl -e 'printf "%.3f", $ARGV[1]-$ARGV[0]' "$t0" "$t1")
    fps=$(perl -e 'printf "%.1f", $ARGV[0]/$ARGV[1]' $((f1-f0)) "$dt")
    echo "  $label (latch=$latch): ${fps} kare/sn (flips=$((f1-f0)), marks=$((m1-m0)) / ${dt}s)"
    echo "    stats : $(n debug.nvaccel_iop_xe_stats)"
    echo "    WS CPU:${cpu}"
    echo "    GT MHz: act=$(n debug.xegfx_gt_act) min=$(n debug.xegfx_gt_min) boosts=$(n debug.nvaccel_iop_xe_boosts) late=$(n debug.nvaccel_iop_xe_late)"
  }

  olc_ab "A) VBlank Latch AÇIK " 1
  olc_ab "B) VBlank Latch KAPALI" 0
  # Güvenli varsayılan (latch=1) geri yüklenir
  sysctl -w debug.nvaccel_iop_xe_async_latch=1 >/dev/null 2>&1 || true

  echo ""
  echo "=== 3. PER-PASS GPU ZAMAN DAMGASI ÖZETİ (nvmtl-passtime) ==="
  PT_FILES=$(find /private/var/folders /tmp -maxdepth 4 -name "nvmtl-passtime-*.log" 2>/dev/null || true)
  if [ -n "$PT_FILES" ]; then
    for pf in $PT_FILES; do
      echo "Dosya: $pf ($(wc -l < "$pf" | tr -d ' ') satır)"
      awk '
        {
          k = $5 " fmt=" $7;
          c[k]++; sum[k] += $9; if ($9 > mx[k]) mx[k] = $9;
          gsum[k] += $11;
          cb[$2] += $9; cbn[$2]++;
        }
        END {
          printf "  %-24s %6s %9s %9s %9s\n", "Boyut / VkFormat", "Pass", "Ort(us)", "Max(us)", "GapOrt(us)";
          for (k in c) printf "  %-24s %6d %9.1f %9.1f %9.1f\n", k, c[k], sum[k]/c[k], mx[k], gsum[k]/c[k];
          n=0; s=0; m=0;
          for (b in cb) { n++; s += cb[b]; if (cb[b] > m) m = cb[b]; }
          if (n) printf "  CB Toplam GPU: %d CB | ort=%.1f us | max=%.1f us\n", n, s/n, m;
        }
      ' "$pf" | sort -k3 -rn
      echo "--- Son 20 pass ---"
      tail -n 20 "$pf"
    done
  else
    echo "  (passtime dosyası oluşmadı; /tmp/nvmtl-passtime-request durumu: $(ls -l /tmp/nvmtl-passtime-request 2>&1 || true))"
  fi

  echo ""
  echo "=== 4. WINDOWSERVER CPU ÖRNEKLEME (1 sn — en sıcak fonksiyonlar) ==="
  if [ -n "$WS_PID" ]; then
    sample "$WS_PID" 1 -file /tmp/ws-sample.txt >/dev/null 2>&1 || true
    if [ -f /tmp/ws-sample.txt ]; then
      grep -E "Sort by top of stack" -A 25 /tmp/ws-sample.txt 2>/dev/null || true
      rm -f /tmp/ws-sample.txt
    fi
  fi
} | tee "$OUT"

chown "$USER_NAME" "$OUT" 2>/dev/null || true
echo ""
echo "Profil kaydedildi: $OUT"
