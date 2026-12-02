#!/bin/bash
# ==============================================================================
# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / Arc 140T 8086:7D51) — macOS 26 Tahoe
# Kapsamlı GPU / 60-120 Hz / Akıcılık Teşhis Scripti (Salt-okunur, yeniden başlatmaz)
#
# Topladığı veriler:
#  1. Yüklü GPU/FB kextleri ve sürümleri
#  2. Çift framebuffer kontrolü (XeGfxIntelFramebuffer vs UEFIGraphicsFB/.Display_boot)
#  3. NVRMTiming, donanım imleci (HW cursor) durumu ve Pipe A/VRR registerları
#  4. AGDC K5 (link, plane-scaler, BGRA, renk katmanı) yanıt sayaçları
#  5. Zero-copy flip, GGTT önbellek, asenkron işçi, zaman çizelgesi (us) ve SLPC GPU MHz
#  6. 6 sn canlı pencere sürükleme FPS + WindowServer CPU % ölçümü
#
# Kullanım: sudo bash scripts/xegfx-tam-teshis.sh
# ==============================================================================
set -u
[ "$(id -u)" = 0 ] || { echo "Başına sudo ekleyin: sudo bash $0"; exit 1; }

U="/Users/${SUDO_USER:-mac}"
D="$U/xegfx-test-logs"
mkdir -p "$D"
OUT="$D/tam-teshis-$(date +%Y%m%d-%H%M%S).txt"

n() { sysctl -n "$1" 2>/dev/null || echo "N/A"; }
rd() {
  sysctl -w debug.nvaccel_mmio_addr="$1" >/dev/null 2>&1 || { echo 0; return; }
  sysctl -x debug.nvaccel_mmio_win 2>/dev/null | sed 's/.*Dump:0x//' | cut -c1-8 | perl -ne 'print unpack("V",pack("H8",$_))'
}
mhz() { perl -e 'printf "%d", ($ARGV[0] & 0x1ff) * 50 / 3' "$1"; }
fc() {
  sysctl -w debug.nvaccel_mmio_addr=$((0x70040)) >/dev/null 2>&1 || { echo 00000000; return; }
  sysctl -x debug.nvaccel_mmio_win 2>/dev/null | sed 's/.*Dump:0x//' | cut -c1-8
}

echo "Kapsamlı GPU/Hz teşhisi başlıyor (~12 sn). Pencere sürükleme istendiğinde bir pencereyi durmadan sürükleyin."

{
  echo "========================================================================"
  echo "IdeaPad Pro 5i Tahoe — Tam GPU / 60-120 Hz Teşhis Raporu"
  echo "Tarih: $(date)"
  echo "macOS: $(sw_vers -productVersion 2>/dev/null) ($(sw_vers -buildVersion 2>/dev/null))"
  echo "boot-args: $(nvram boot-args 2>/dev/null || true)"
  echo "========================================================================"

  echo ""
  echo "=== 1. YÜKLÜ KEXTLER ==="
  kmutil showloaded --list-only 2>/dev/null | grep -iE "watchthelight|UEFIGraphics|IOAccelerator|IOGraphics|NDRV" || true

  echo ""
  echo "=== 2. FRAMEBUFFER & EKRAN DÜĞÜMLERİ (Çift FB / NVRMTiming Kontrolü) ==="
  ioreg -rc IOFramebuffer -d 2 2>/dev/null | grep -E '\+-o |IOClass|NVRMTiming|IOFBDependent|IOFBWaitCursorPeriod|IODisplayEDID' | head -n 60 || true
  echo "--- SPDisplaysDataType ---"
  system_profiler SPDisplaysDataType 2>/dev/null | head -n 40 || true

  echo ""
  echo "=== 3. XeGfxIntelFB LOGLARI (HW Cursor / NVRMTiming / VBL / Refresh) ==="
  /usr/bin/log show --last 24h --predicate 'eventMessage CONTAINS "XeGfxIntelFB:"' --style compact 2>/dev/null | tail -n 30 || true

  echo ""
  echo "=== 4. AGDC K5 DURUMU (BGRA & Renk Katmanı & Plane Boyutu) ==="
  for k in debug.xegfx_agdc debug.xegfx_agdc_k5 debug.xegfx_agdc_k5_link debug.xegfx_agdc_k5_caps \
           debug.xegfx_agdc_k5_bgra debug.xegfx_agdc_k5_colour debug.xegfx_agdc_k5_colour_answers \
           debug.xegfx_agdc_k5_why debug.xegfx_agdc_fbmap debug.xegfx_agdc_fbcapex \
           debug.xegfx_agdc_fbcapex_asked debug.xegfx_agdc_fbcapex_served; do
    printf "  %-38s = %s\n" "$k" "$(n "$k")"
  done

  echo ""
  echo "=== 5. PIPE A, VRR, HARDWARE CURSOR REGISTERLARI & GERÇEK YENİLEME HIZI ==="
  if sysctl debug.nvaccel_mmio_addr >/dev/null 2>&1; then
    printf "  TRANS_HTOTAL (0x60000) = 0x%08x\n" "$(rd $((0x60000)))"
    printf "  TRANS_VTOTAL (0x6000C) = 0x%08x\n" "$(rd $((0x6000c)))"
    printf "  TRANS_VRR_CTL(0x60420) = 0x%08x\n" "$(rd $((0x60420)))"
    printf "  VRR_VMAX     (0x60424) = %u\n"     "$(rd $((0x60424)))"
    printf "  VRR_VMIN     (0x60434) = %u\n"     "$(rd $((0x60434)))"
    printf "  VRR_FLIPLINE (0x60438) = %u\n"     "$(rd $((0x60438)))"
    printf "  TRANS_PUSH   (0x60A70) = 0x%08x\n" "$(rd $((0x60a70)))"
    printf "  CUR_CTL_A    (0x70080) = 0x%08x (0=yazılım imleci, !=0 donanım imleci)\n" "$(rd $((0x70080)))"
    printf "  CUR_BASE_A   (0x70084) = 0x%08x\n" "$(rd $((0x70084)))"
    printf "  PLANE_CTL_1A (0x70180) = 0x%08x\n" "$(rd $((0x70180)))"
    printf "  PLANE_SURF_1A(0x7019C) = 0x%08x\n" "$(rd $((0x7019c)))"
    printf "  PLANE_LIVE_1A(0x701AC) = 0x%08x\n" "$(rd $((0x701ac)))"
    printf "  PLANE_BUF_1A (0x7027C) = 0x%08x\n" "$(rd $((0x7027c)))"
    a=$(fc); t0=$(perl -MTime::HiRes=time -e 'print time'); sleep 1; b=$(fc); t1=$(perl -MTime::HiRes=time -e 'print time')
    printf "  Ölçülen Pipe A yenileme = %s\n" "$(perl -e '($a,$b,$t0,$t1)=@ARGV; sub u32{unpack("V",pack("H8",$_[0]))} printf "%.2f Hz",(u32($b)-u32($a))/($t1-$t0)' "$a" "$b" "$t0" "$t1")"
    cap=$(rd $((0x138000))); rpe=$(rd $((0x13800c)))
    echo "  GPU saat sınırları: RPn $(mhz $((cap >> 16))) MHz, RP1 $(mhz "$rpe") MHz, RP0 $(mhz "$cap") MHz"
  else
    echo "  (MMIO sysctl yüklü değil — XeGfxAccel aktif değil)"
  fi

  echo ""
  echo "=== 6. FLIP / SYNC / CACHE / SLPC BOOST SAYAÇLARI ==="
  for k in debug.nvaccel_heads_piped debug.nvaccel_iop debug.nvaccel_iop_ok debug.nvaccel_iop_fail \
           debug.nvaccel_iop_zcflip debug.nvaccel_iop_zc_flips debug.nvaccel_iop_zc_fallback \
           debug.nvaccel_iop_zc_fail debug.nvaccel_iop_zc_latch_miss debug.nvaccel_iop_zc_nowait \
           debug.nvaccel_iop_zc_cache debug.nvaccel_iop_zc_cache_hit debug.nvaccel_iop_zc_cache_miss \
           debug.nvaccel_surface_gpu_on debug.nvaccel_surface_gpu_marks debug.nvaccel_surface_gpu_seq_marks \
           debug.nvaccel_surface_gpu_waits debug.nvaccel_surface_gpu_timeouts debug.nvaccel_surface_gpu_wait_max_us \
           debug.nvaccel_iop_xe_async debug.nvaccel_iop_xe_async_latch debug.nvaccel_iop_xe_async_flips \
           debug.nvaccel_iop_xe_async_drop debug.nvaccel_iop_xe_async_fail debug.nvaccel_iop_xe_stats \
           debug.nvaccel_iop_xe_boost_us debug.nvaccel_iop_xe_boost_floor debug.nvaccel_iop_xe_boosts \
           debug.nvaccel_iop_xe_late debug.nvaccel_xe_vtotal debug.xegfx_gt_act debug.xegfx_gt_min; do
    printf "  %-40s = %s\n" "$k" "$(n "$k")"
  done

  echo ""
  echo "=== 7. İŞARET DOSYALARI (/Library/XeGfx & /Library/GPUBundles) & NVMTL OPT-SHADOW ==="
  ls -la /Library/XeGfx 2>/dev/null || true
  cat /Library/GPUBundles/nvmtl-allow.txt 2>/dev/null | head -n 20 || true
  for lg in /tmp/nvmtl-WindowServer*.log /var/log/nvmtl*.log /Library/Logs/nvmtl*.log; do
    [ -f "$lg" ] || continue
    grep -E "opt-shadow|selector 13|HIGH_KHR" "$lg" 2>/dev/null | tail -n 12 || true
  done

  echo ""
  echo "=== 8. CANLI 6 SN PENCERE SÜRÜKLEME ÖLÇÜMÜ ==="
  echo ">>> ŞİMDİ 6 SANİYE BOYUNCA BİR PENCEREYİ (ör. Finder) DURMADAN SÜRÜKLEYİN! <<<" >&2
  sleep 2
  WS_PID=$(pgrep -x WindowServer | head -1 || true)
  f0=$(n debug.nvaccel_iop_ok); [ "$f0" = "N/A" ] && f0=0
  z0=$(n debug.nvaccel_iop_zc_flips); [ "$z0" = "N/A" ] && z0=0
  m0=$(n debug.nvaccel_surface_gpu_marks); [ "$m0" = "N/A" ] && m0=0
  h0=$(n debug.nvaccel_iop_zc_cache_hit); [ "$h0" = "N/A" ] && h0=0
  ms0=$(n debug.nvaccel_iop_zc_cache_miss); [ "$ms0" = "N/A" ] && ms0=0
  t0=$(perl -MTime::HiRes=time -e 'print time')
  clks=""
  cpus=""
  for _ in $(seq 1 12); do
    if sysctl debug.nvaccel_mmio_addr >/dev/null 2>&1; then
      clks="$clks $(mhz "$(rd $((0xc60)))")"
    fi
    if [ -n "$WS_PID" ]; then
      cpus="$cpus $(ps -o %cpu= -p "$WS_PID" 2>/dev/null | tr -d ' ')"
    fi
    sleep 0.5
  done
  t1=$(perl -MTime::HiRes=time -e 'print time')
  f1=$(n debug.nvaccel_iop_ok); [ "$f1" = "N/A" ] && f1=0
  z1=$(n debug.nvaccel_iop_zc_flips); [ "$z1" = "N/A" ] && z1=0
  m1=$(n debug.nvaccel_surface_gpu_marks); [ "$m1" = "N/A" ] && m1=0
  h1=$(n debug.nvaccel_iop_zc_cache_hit); [ "$h1" = "N/A" ] && h1=0
  ms1=$(n debug.nvaccel_iop_zc_cache_miss); [ "$ms1" = "N/A" ] && ms1=0
  dt=$(perl -e 'printf "%.3f", $ARGV[1]-$ARGV[0]' "$t0" "$t1")
  fps=$(perl -e 'printf "%.1f", $ARGV[0]/$ARGV[1]' $((f1-f0)) "$dt")
  zfps=$(perl -e 'printf "%.1f", $ARGV[0]/$ARGV[1]' $((z1-z0)) "$dt")
  echo "  Süre: ${dt}s | iop_ok: $((f1-f0)) (${fps} kare/sn) | zc_flips: $((z1-z0)) (${zfps} kare/sn)"
  echo "  İşaretler: $((m1-m0)) | GGTT cache hit/miss: $((h1-h0))/$((ms1-ms0))"
  echo "  GPU MHz örnekleri  :$clks"
  echo "  WindowServer CPU % :$cpus"
  echo "  Son flip stats     : $(n debug.nvaccel_iop_xe_stats)"
} 2>&1 | tee "$OUT"

chown "${SUDO_USER:-mac}" "$OUT" 2>/dev/null || true
echo ""
echo "Tam teşhis raporu kaydedildi: $OUT"
