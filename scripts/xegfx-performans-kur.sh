#!/bin/bash
# ==============================================================================
# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / Arc 140T 8086:7D51) — macOS 26 Tahoe
# 60 Hz / 120 Hz Akıcılık & Performans Paketi (Yamalar 0008-0011 + IntelFB 0.10.1)
#
# Çözdüğü 6 kök neden:
#  1. [Yama 0009 KRİTİK] Yama 0007'de nvXeAsyncStart, senkron nvSurfWaitReady ve
#     20.7 MB iopMapSurface'in ARKASINDA kalıyordu -> WindowServer hâlâ her karede
#     GPU'yu bloke ediyordu. Artık Intel zero-copy en başta çalışır (<5 us).
#  2. [Yama 0009] 4-slot GGTT önbelleği: Her karede 5063 sayfa wire/map/unmap
#     (10.126 MMIO yazımı) yerine önbellekten tek PLANE_SURF yazımı (~2 us).
#  3. [Yama 0009] Asenkron işçide hibrit vblank latch (PLANE_SURFLIVE) + zaman
#     çizelgesi telemetrisi (debug.nvaccel_iop_xe_stats): çift tampon yırtılma ve
#     FPS yarılanması giderilir.
#  4. [Yama 0008] XeGfxAGDC K5 BGRA (0x10001) + Apple ICL renk katmanları (1/2/4):
#     CoreDisplay'in her karede çalıştırdığı fazladan 2880x1800 GPUPass kalkar.
#  5. [IntelFB 0.10.1] Samsung ATNA40HQ01'in boş EDID DTD'si yüzünden AGDC'nin
#     2560x1600@165Hz Legion zamanlamasına düşmesi düzeltilir (Pipe A canlı kayıt
#     okuma -> gerçek 2880x1800 NVRMTiming), 0.10 donanım imleci (her GOP tabanı)
#     açılır, isteğe bağlı -xe120hz ile açılıştan 120.00 Hz macOS bildirimi eklenir.
#  6. [Yama 0010 + 0011] Geciken karelerde SLPC GPU saat tabanını 800 MHz -> 2350 MHz
#     yükseltme (~/src/xe-src varsa XeGfx.kext ile) + WindowServer HIGH Vulkan kuyruk.
#
# Kullanım:
#   sudo bash scripts/xegfx-performans-kur.sh           # derle + yedekle + kur (1 reboot)
#   sudo bash scripts/xegfx-performans-kur.sh test      # reboot sonrası 60/120 Hz ölç + onayla
#   sudo bash scripts/xegfx-performans-kur.sh 120hz-ac  # SSD EFI boot-args'a -xe120hz ekle
#   sudo bash scripts/xegfx-performans-kur.sh 120hz-kapat # -xe120hz kaldır
#   sudo bash scripts/xegfx-performans-kur.sh geri      # son yedekten tüm sürücüleri geri al
# ==============================================================================
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Başına sudo ekleyin: sudo bash $0 ${1:-}"; exit 1; }

USER_NAME="${SUDO_USER:-mac}"
U="/Users/$USER_NAME"
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"
EXT="/Library/Extensions"
D="/Library/XeGfx"
GB="/Library/GPUBundles/NVMTLDriver.bundle"
PL="$GB/Contents/MacOS/NVMTLDriver"
VK="/Library/GPUBundles/nvmtl/libvulkan_intel.dylib"
KC="/Library/KernelCollections/AuxiliaryKernelExtensions.kc"
KB="/System/Library/KernelCollections/BootKernelExtensions.kc"
KS="/System/Library/KernelCollections/SystemKernelExtensions.kc"
KARG=(--allow-missing-kdk)
[ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
PB="/usr/libexec/PlistBuddy"
GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"

mkdir -p "$D" "$U/xegfx-test-logs"
LOG="$U/xegfx-test-logs/performans-kur-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1

run_as_user() {
  su -l "$USER_NAME" -c "$*"
}

case "${1:-kur}" in
  geri)
    BK=$(ls -dt "$D"/perf-backup-* 2>/dev/null | head -1 || true)
    [ -n "$BK" ] || { echo "HATA: Yedek bulunamadı ($D/perf-backup-*)"; exit 1; }
    echo "Yedekten geri yükleniyor: $BK"
    for k in XeGfx XeGfxAccel XeGfxAGDC XeGfxIntelFB; do
      if [ -d "$BK/$k.kext" ]; then
        rm -rf "$EXT/$k.kext"
        ditto "$BK/$k.kext" "$EXT/$k.kext"
      fi
    done
    if [ -f "$BK/NVMTLDriver" ]; then
      cp -p "$BK/NVMTLDriver" "$PL"
      codesign -s - -f "$GB" >/dev/null 2>&1 || true
    fi
    if [ -f "$BK/libvulkan_intel.dylib" ]; then
      cp -p "$BK/libvulkan_intel.dylib" "$VK"
    fi
    if [ -f "$BK/AuxiliaryKernelExtensions.kc" ]; then
      cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"
    fi
    rm -f "$D/akici" "$D/hz120"
    echo "✓ Tüm sürücüler, plugin, Vulkan ANV ve AuxKC geri yüklendi. Şimdi yeniden başlatın."
    exit 0
    ;;

  hizli-kur)
    NEWPL="$U/src/XeGfx-build-perf/plugin/NVMTLDriver"
    NEWVK="$U/src/XeGfx-build-perf/mesa/libvulkan_intel.dylib"
    [ -f "$NEWPL" ] || { echo "HATA: $NEWPL bulunamadı."; exit 1; }
    grep -a -q "96-slot IOSurfaceID cache" "$NEWPL" || { echo "HATA: NVMTLDriver içinde Yama 0015 (IOSurface host-import cache) yok!"; exit 1; }
    grep -a -q "arena: image memory" "$NEWPL" || { echo "HATA: NVMTLDriver içinde Yama 0015 (64 MiB image arena) yok!"; exit 1; }
    grep -a -q "COPIED read-only" "$NEWPL" || echo "UYARI: NVMTLDriver içinde Yama 0017 (RO hostPtr + dirty-rect opt_resolve + desc recycle) yok."
    BK="$D/userland-backup-$(date +%Y%m%d-%H%M%S)"
    mkdir -p "$BK"
    cp -p "$PL" "$BK/NVMTLDriver"
    [ -f "$VK" ] && cp -p "$VK" "$BK/libvulkan_intel.dylib"
    echo "✓ Kullanıcı alanı yedeği alındı: $BK"
    cp "$NEWPL" "$PL.new"
    chown root:wheel "$PL.new"
    chmod 755 "$PL.new"
    mv -f "$PL.new" "$PL"
    xattr -cr "$GB" 2>/dev/null || true
    codesign -s - -f "$GB" >/dev/null 2>&1 || true
    echo "✓ NVMTLDriver (Yama 0015-0017: host cache + arena + RO SubmitAhead + dirty-rect opt_resolve + desc recycle) kuruldu."
    if [ -f "$NEWVK" ] && grep -a -q "XEMTL_PTR_PUSH" "$NEWVK"; then
      cp "$NEWVK" "$VK.new"
      chown root:wheel "$VK.new"
      chmod 755 "$VK.new"
      mv -f "$VK.new" "$VK"
      echo "✓ Mesa ANV libvulkan_intel.dylib (Yama 0033: UBO pointer-push + SSBO-push) kuruldu."
    fi
    chown "$USER_NAME" "$LOG" 2>/dev/null || true
    echo "→ WindowServer yeniden başlatılıyor (oturum giriş ekranına dönecektir; geri almak için: sudo bash $0 hizli-geri)..."
    killall -9 WindowServer 2>/dev/null || true
    exit 0
    ;;

  hizli-geri)
    BK=$(ls -dt "$D"/userland-backup-* "$D"/perf-backup-* 2>/dev/null | head -1 || true)
    [ -n "$BK" ] || { echo "HATA: Kullanıcı alanı yedeği bulunamadı."; exit 1; }
    echo "Yedekten geri yükleniyor: $BK"
    if [ -f "$BK/NVMTLDriver" ]; then
      cp -p "$BK/NVMTLDriver" "$PL"
      codesign -s - -f "$GB" >/dev/null 2>&1 || true
    fi
    if [ -f "$BK/libvulkan_intel.dylib" ]; then
      cp -p "$BK/libvulkan_intel.dylib" "$VK"
    fi
    echo "✓ NVMTLDriver + libvulkan_intel.dylib geri yüklendi. WindowServer yeniden başlatılıyor..."
    killall -9 WindowServer 2>/dev/null || true
    exit 0
    ;;

  120hz-ac|120hz-kapat)
    EFI_SLICE=$(diskutil list internal physical | awk '/ EFI /{if(!f){print $NF; f=1}}')
    [ -n "${EFI_SLICE:-}" ] || { echo "HATA: Dahili EFI bölümü bulunamadı."; exit 1; }
    diskutil mount "$EFI_SLICE" >/dev/null || true
    MNT=$(diskutil info "$EFI_SLICE" | awk -F': *' '/Mount Point/{print $2}')
    CFG="$MNT/EFI/OC/config.plist"
    [ -f "$CFG" ] || { echo "HATA: $CFG bulunamadı."; exit 1; }
    cp -p "$CFG" "$CFG.oncesi-120hz"
    CUR=$("$PB" -c "Print :NVRAM:Add:$GUID:boot-args" "$CFG" 2>/dev/null || echo "")
    if [ "$1" = "120hz-ac" ]; then
      case " $CUR " in
        *" -xe120hz "*) NEW="$CUR" ;;
        *) NEW="$CUR -xe120hz" ;;
      esac
      NEW=$(printf '%s' "$NEW" | sed -E 's/ +/ /g; s/^ //; s/ $//')
      "$PB" -c "Set :NVRAM:Add:$GUID:boot-args $NEW" "$CFG"
      echo "✓ SSD EFI boot-args güncellendi (-xe120hz EKLENDİ): $NEW"
      echo "  Yeniden başlatınca macOS, CoreDisplay ve Ekranlar Ayarları doğrudan 120.00 Hz görecek."
      echo "  Geri almak için: sudo bash $0 120hz-kapat"
    else
      NEW=$(printf ' %s ' "$CUR" | sed -E 's/ -xe120hz / /g; s/ +/ /g; s/^ //; s/ $//')
      "$PB" -c "Set :NVRAM:Add:$GUID:boot-args $NEW" "$CFG"
      echo "✓ SSD EFI boot-args güncellendi (-xe120hz KALDIRILDI): $NEW"
    fi
    exit 0
    ;;

  test)
    echo "=== Performans Paketi Doğrulama & 60/120 Hz Ölçüm ==="
    if [ "$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)" = 0 ]; then
      echo "GPU henüz devreye alınmamış. Giriş ekranında ~1 dk bekledikten sonra tekrar çalıştırın"
      echo "veya elle başlatın: sudo bash $REPO/scripts/xegfx-hepsi.sh flip"
      exit 1
    fi
    sysctl -w debug.nvaccel_iop_zcflip=1 debug.nvaccel_iop_zc_nowait=1 \
              debug.nvaccel_iop_zc_cache=1 debug.nvaccel_iop_xe_async=1 \
              debug.nvaccel_iop_xe_async_latch=1 debug.nvaccel_surface_gpu_on=1 >/dev/null 2>&1 || true
    sleep 2
    n() { sysctl -n "$1" 2>/dev/null || echo 0; }
    olc() {
      local label=$1 f0 f1 h0 h1 ms0 ms1 t0 t1 dt fps
      f0=$(n debug.nvaccel_iop_ok); h0=$(n debug.nvaccel_iop_zc_cache_hit); ms0=$(n debug.nvaccel_iop_zc_cache_miss)
      t0=$(perl -MTime::HiRes=time -e 'print time'); sleep 6; t1=$(perl -MTime::HiRes=time -e 'print time')
      f1=$(n debug.nvaccel_iop_ok); h1=$(n debug.nvaccel_iop_zc_cache_hit); ms1=$(n debug.nvaccel_iop_zc_cache_miss)
      dt=$(perl -e 'printf "%.3f", $ARGV[1]-$ARGV[0]' "$t0" "$t1")
      fps=$(perl -e 'printf "%.1f", $ARGV[0]/$ARGV[1]' $((f1-f0)) "$dt")
      echo "  $label: ${fps} kare/sn | GGTT cache hit/miss: $((h1-h0))/$((ms1-ms0)) | stats: $(n debug.nvaccel_iop_xe_stats)"
    }
    echo "AGDC K5 BGRA=$(n debug.xegfx_agdc_k5_bgra) colour=$(n debug.xegfx_agdc_k5_colour) colour_ans=$(n debug.xegfx_agdc_k5_colour_answers) link=$(n debug.xegfx_agdc_k5_link) caps=$(n debug.xegfx_agdc_k5_caps)"
    echo "SLPC boost: act=$(n debug.xegfx_gt_act) MHz min=$(n debug.xegfx_gt_min) MHz boosts=$(n debug.nvaccel_iop_xe_boosts) late=$(n debug.nvaccel_iop_xe_late)"
    echo "Marks: total=$(n debug.nvaccel_surface_gpu_marks) seq13=$(n debug.nvaccel_surface_gpu_seq_marks) waits=$(n debug.nvaccel_surface_gpu_waits) timeouts=$(n debug.nvaccel_surface_gpu_timeouts) max_us=$(n debug.nvaccel_surface_gpu_wait_max_us)"
    echo ""
    echo "Şimdi 14 saniye boyunca bir pencereyi (Finder vb.) ekranda durmadan sürükleyin!"
    echo "3..."; sleep 1; echo "2..."; sleep 1; echo "1..."; sleep 1
    olc "Mevcut Hz (akıcı+cache+latch)"
    vt0=$(n debug.nvaccel_xe_vtotal)
    if sysctl -w debug.nvaccel_xe_vtotal=1920 >/dev/null 2>&1; then
      sleep 1
      olc "120 Hz VRR (VTOTAL=1920)     "
    fi
    a=""
    read -r -t 20 -p "Ekran akıcı ve düzgün mü? Kalıcı yapmak için 20 sn içinde 'e' yazıp Enter: " a || true
    if [ "$a" = "e" ]; then
      touch "$D/akici" "$D/hz120"
      echo "✓ Kalıcı yapıldı: her açılışta akıcı mod + GGTT cache + vblank latch + 120 Hz açılacak."
      echo "  macOS'un açılıştan itibaren 120.00 Hz raporlaması için: sudo bash $0 120hz-ac"
    else
      sysctl -w debug.nvaccel_xe_vtotal="$vt0" >/dev/null 2>&1 || true
      echo "Onay gelmedi; 120 Hz eski haline alındı (sürücü kurulu kalır)."
    fi
    chown "$USER_NAME" "$LOG" 2>/dev/null || true
    exit 0
    ;;
esac

# ==============================================================================
# ADIM 1: Kaynak ağaç hazırlama ve 0001-0011 + IntelFB 0.10.1 yamalarını uygulama
# ==============================================================================
echo "====================================================================="
echo "  IdeaPad Pro 5i Tahoe — Performans & 120 Hz Sürücü Paketi Derleme"
echo "====================================================================="

WORK="$U/src/WTLIntelGfx-perf"
OUTROOT="$U/src/XeGfx-build-perf"
DEPS="$U/src/deps"
OGKM="$DEPS/open-gpu-615.78.08"
WTL_UPSTREAM_REV="137618a"

[ -d "$OGKM/src/nvidia/generated" ] || { echo "HATA: $OGKM bulunamadı. Önce 5-grafik-kur.sh ile kaynakları hazırlayın."; exit 1; }
[ -d "$DEPS/Vulkan-Headers/include" ] || { echo "HATA: $DEPS/Vulkan-Headers bulunamadı."; exit 1; }

echo "=== [1/4] Temiz WTLIntelGfx ($WTL_UPSTREAM_REV) hazırlanıyor ve yamalar uygulanıyor ==="
run_as_user "
set -euo pipefail
mkdir -p '$U/src' '$OUTROOT/kexts' '$OUTROOT/plugin'
if [ ! -d '$WORK/.git' ]; then
  if [ -d '$U/src/WTLIntelGfx/.git' ]; then
    git clone -q '$U/src/WTLIntelGfx' '$WORK'
  else
    git clone -q https://github.com/watchthelight-labs/WTLIntelGfx.git '$WORK'
  fi
fi
cd '$WORK'
git fetch -q origin main 2>/dev/null || true
git rev-parse --verify -q '$WTL_UPSTREAM_REV^{commit}' >/dev/null || git fetch -q origin '$WTL_UPSTREAM_REV' 2>/dev/null || true
git reset -q --hard '$WTL_UPSTREAM_REV'
git clean -qfdx
for p in '$REPO'/gpu/patches/wtlintelgfx/00*.patch; do
  echo '  [YAMA]' \$(basename \"\$p\")
  git apply \"\$p\"
done
echo '  [YAMA] 0002-xifb-0.10-bootvram-hwcursor-pipetiming-vbl-120hz.patch'
git apply '$REPO/gpu/patches/xegfxintelfb/0002-xifb-0.10-bootvram-hwcursor-pipetiming-vbl-120hz.patch'
"

echo "=== [2/4] Kextler ve Metal Plugin derleniyor ==="
run_as_user "
set -euo pipefail
export SDKROOT=\"\$(xcrun --sdk macosx --show-sdk-path)\"
export OGKM='$OGKM'
export OUTROOT='$OUTROOT/kexts'
export XEGFX_DEPS='$DEPS'
export XEGFX_OUT='$OUTROOT'
export RELEASE=1
cd '$WORK'
echo '→ Kullanılan macOS SDK:' \"\$SDKROOT\"
echo '→ XeGfxAccel.kext (Tahoe 26) derleniyor...'
bash build/build_xegfxaccel.sh
echo '→ XeGfxAGDC.kext (BGRA + renk katmanları) derleniyor...'
bash build/build_xegfxagdc.sh
echo '→ XeGfxIntelFB.kext (0.10.1 + 128x128 HW cursor + Pipe A NVRMTiming + adaptive VBL + -xe120hz) derleniyor...'
sed -i '' 's/-Werror //g' build/build_xegfxintelfb.sh 2>/dev/null || true
bash build/build_xegfxintelfb.sh
echo '→ NVMTLDriver (Metal plugin + XGDR selector 13 + Tile4+CCS fullscreen opt-shadow + -O2) derleniyor...'
sed -i '' 's/ -O1 / -O2 /g' build/build_plugin.sh 2>/dev/null || true
bash build/build_plugin.sh
"

BUILT_XEGFX=0
if [ -f "/Library/Extensions/XeGfx.kext/Contents/MacOS/XeGfx" ] \
   && grep -a -q "xegfx_gt_min" "/Library/Extensions/XeGfx.kext/Contents/MacOS/XeGfx" \
   && grep -a -q "mtl_guc_70.bin" "/Library/Extensions/XeGfx.kext/Contents/MacOS/XeGfx"; then
  echo "✓ Kurulu XeGfx.kext zaten SLPC (xgGtMin + debug.xegfx_gt_min) + gömülü mtl_guc_70.bin içeriyor — yeniden derleme atlandı (hızlı kurulum)."
elif [ -d "$U/src/xe-src/drm-kmod" ] && [ -d "$U/src/xe-src/freebsd" ]; then
  FW_SRC=""
  if [ -f "$U/src/xe-src/linux-firmware/mtl_guc_70.bin" ]; then
    FW_SRC="$U/src/xe-src/linux-firmware"
  elif [ -f "/Library/Extensions/XeGfx.kext/Contents/Resources/mtl_guc_70.bin" ]; then
    FW_SRC="/Library/Extensions/XeGfx.kext/Contents/Resources"
  fi
  if [ -n "$FW_SRC" ]; then
    echo "→ ~/src/xe-src + GuC firmware ($FW_SRC) mevcut: XeGfx.kext (SLPC debug.xegfx_gt_min + xgGtMin) derleniyor..."
    if run_as_user "export SDKROOT=\"\$(xcrun --sdk macosx --show-sdk-path)\" NO_LINKCHECK=1; cd '$WORK' && mkdir -p out/fw && \
      cp '$FW_SRC/mtl_guc_70.bin' out/fw/mtl_guc_70.bin && \
      if [ -f '$FW_SRC/LICENSE.i915' ]; then cp '$FW_SRC/LICENSE.i915' out/fw/LICENSE.i915; else : > out/fw/LICENSE.i915; fi && \
      export XEGFX_FW=\"\$PWD/out/fw\"; \
      B=\$(sw_vers -buildVersion); \
      if [ ! -f \"\$HOME/.cache/xegfx/kpi-\$B.json\" ]; then \
        mkdir -p out/kpi-cache; export XEGFX_KPI_CACHE=\"\$PWD/out/kpi-cache\"; \
        python3 -c 'import json,sys; b=sys.argv[1]; allow=[l.strip() for l in open(\"tools/xnu-allow.txt\") if l.strip()]; json.dump({\"build\":b,\"full\":True,\"exported\":{\"_\"+s:\"xnu\" for s in allow},\"absent\":[]}, open(f\"out/kpi-cache/kpi-{b}.json\",\"w\"))' \"\$B\"; \
      fi; \
      bash build/build_xegfx.sh"; then
      if [ -d "$WORK/out/XeGfx.kext" ] \
         && grep -a -q "xegfx_gt_min" "$WORK/out/XeGfx.kext/Contents/MacOS/XeGfx" \
         && grep -a -q "mtl_guc_70.bin" "$WORK/out/XeGfx.kext/Contents/MacOS/XeGfx"; then
        BUILT_XEGFX=1
        echo "✓ XeGfx.kext (SLPC xgGtMin + debug.xegfx_gt_min + gömülü mtl_guc_70.bin) derlendi ve doğrulandı."
      else
        echo "UYARI: Yeni XeGfx.kext sembol/firmware doğrulamasından geçemedi — mevcut kurulu XeGfx.kext korunacak."
      fi
    else
      echo "UYARI: XeGfx.kext derlemesi atlandı (mevcut kurulu XeGfx.kext korunacak; diğer tüm yamalar yine aktif!)."
    fi
  else
    echo "NOT: mtl_guc_70.bin bulunamadı — mevcut kurulu XeGfx.kext korunacak (SLPC hariç diğer tüm yamalar aktif)."
  fi
else
  echo "NOT: ~/src/xe-src bulunmadığı için XeGfx.kext (SLPC xgGtMin) yeniden derlenmedi; mevcut kurulu XeGfx.kext korunacak."
fi

NEWACC="$OUTROOT/kexts/XeGfxAccel/26/XeGfxAccel.kext"
NEWAGDC="$OUTROOT/kexts/XeGfxAGDC/XeGfxAGDC.kext"
NEWFB="$OUTROOT/kexts/XeGfxIntelFB/XeGfxIntelFB.kext/Contents/MacOS/XeGfxIntelFB"
[ -f "$NEWFB" ] || NEWFB="$OUTROOT/kexts/XeGfxIntelFB/XeGfxIntelFB/XeGfxIntelFB.kext/Contents/MacOS/XeGfxIntelFB"
NEWPL="$OUTROOT/plugin/NVMTLDriver"

# Sembol doğrulamaları (pipefail + SIGPIPE olmaması için doğrudan grep -a -q)
grep -a -q "nvaccel_iop_zc_cache"               "$NEWACC/Contents/MacOS/XeGfxAccel" || { echo "HATA: XeGfxAccel içinde GGTT cache yok!"; exit 1; }
grep -a -q "nvaccel_iop_xe_stats"               "$NEWACC/Contents/MacOS/XeGfxAccel" || { echo "HATA: XeGfxAccel içinde timeline stats yok!"; exit 1; }
grep -a -q "nvaccel_surface_gpu_seq_marks"      "$NEWACC/Contents/MacOS/XeGfxAccel" || { echo "HATA: XeGfxAccel içinde selector 13 seq_marks yok!"; exit 1; }
grep -a -q "xegfx_agdc_k5_bgra"                 "$NEWAGDC/Contents/MacOS/XeGfxAGDC" || { echo "HATA: XeGfxAGDC içinde BGRA K5 yok!"; exit 1; }
grep -a -q "NVRMTiming ("                       "$NEWFB"                            || { echo "HATA: XeGfxIntelFB içinde PipeA NVRMTiming yok!"; exit 1; }
grep -a -q "VK_QUEUE_GLOBAL_PRIORITY_HIGH_KHR"  "$NEWPL"                            || { echo "HATA: NVMTLDriver içinde HIGH priority yok!"; exit 1; }
grep -a -q "Tile4+CCS opt-shadow"               "$NEWPL"                            || { echo "HATA: NVMTLDriver içinde Tile4+CCS opt-shadow yok!"; exit 1; }
grep -a -q "96-slot IOSurfaceID cache"          "$NEWPL"                            || { echo "HATA: NVMTLDriver içinde Yama 0015 host-import cache yok!"; exit 1; }
grep -a -q "arena: image memory"                "$NEWPL"                            || { echo "HATA: NVMTLDriver içinde Yama 0015 image arena yok!"; exit 1; }
echo "✓ Tüm yeni ikililer (Faz 1 + Faz 2 + Faz 3 host-import cache & image arena) doğrulandı."

echo "=== [3/4] Yedek alınıyor ve AuxKC güvenli biçimde yeniden derleniyor ==="
BK="$D/perf-backup-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$BK"
cp -p "$KC" "$BK/"
for k in XeGfx XeGfxAccel XeGfxAGDC XeGfxIntelFB; do
  [ -d "$EXT/$k.kext" ] && ditto "$EXT/$k.kext" "$BK/$k.kext"
done
cp -p "$PL" "$BK/NVMTLDriver"
[ -f "$VK" ] && cp -p "$VK" "$BK/libvulkan_intel.dylib"
echo "✓ Yedek kaydedildi: $BK"

OLD_KEXTS=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}')

restore_all() {
  for k in XeGfx XeGfxAccel XeGfxAGDC XeGfxIntelFB; do
    if [ -d "$BK/$k.kext" ]; then
      rm -rf "$EXT/$k.kext"
      ditto "$BK/$k.kext" "$EXT/$k.kext"
    fi
  done
}

# XeGfxAccel & XeGfxAGDC: yeni bundle
rm -rf "$EXT/XeGfxAccel.kext.new"; ditto "$NEWACC" "$EXT/XeGfxAccel.kext.new"
rm -rf "$EXT/XeGfxAGDC.kext.new";  ditto "$NEWAGDC" "$EXT/XeGfxAGDC.kext.new"
# XeGfxIntelFB: mevcut 0x7d518086 Info.plist korunur, ikili 0.10.1 ile güncellenir, PWM olmayan XeGfxBacklight temizlenir
rm -rf "$EXT/XeGfxIntelFB.kext.new"; ditto "$EXT/XeGfxIntelFB.kext" "$EXT/XeGfxIntelFB.kext.new"
cp "$NEWFB" "$EXT/XeGfxIntelFB.kext.new/Contents/MacOS/XeGfxIntelFB"
plutil -replace CFBundleVersion -string 0.10.1 "$EXT/XeGfxIntelFB.kext.new/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string 0.10.1 "$EXT/XeGfxIntelFB.kext.new/Contents/Info.plist"
"$PB" -c "Set :IOKitPersonalities:XeGfxIntelFramebuffer:IOPCIMatch 0x7d518086 0x7d678086" "$EXT/XeGfxIntelFB.kext.new/Contents/Info.plist" 2>/dev/null || true
"$PB" -c "Delete :IOKitPersonalities:XeGfxBacklight" "$EXT/XeGfxIntelFB.kext.new/Contents/Info.plist" 2>/dev/null || true
codesign -s - -f "$EXT/XeGfxIntelFB.kext.new" >/dev/null 2>&1 || true

TARGETS=(XeGfxAccel XeGfxAGDC XeGfxIntelFB)
if [ "$BUILT_XEGFX" = 1 ]; then
  rm -rf "$EXT/XeGfx.kext.new"; ditto "$WORK/out/XeGfx.kext" "$EXT/XeGfx.kext.new"
  TARGETS+=(XeGfx)
fi

for k in "${TARGETS[@]}"; do
  find "$EXT/$k.kext.new" -name '._*' -delete
  chown -R root:wheel "$EXT/$k.kext.new"
  chmod -R 755 "$EXT/$k.kext.new"
  rm -rf "$EXT/$k.kext"
  mv "$EXT/$k.kext.new" "$EXT/$k.kext"
done

NEW_KC="$KC.perf-new"
rm -f "$NEW_KC"
if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW_KC" -z > "$BK/kmutil.log" 2>&1; then
  echo "HATA: AuxKC derlenemedi ($BK/kmutil.log). Eski sürücüler geri konuldu, hiçbir şey değişmedi."
  restore_all
  exit 1
fi

INS=$(kmutil inspect -a x86_64 -A "$NEW_KC" 2>/dev/null)
miss=0
for b in $OLD_KEXTS; do
  grep -q "^$b[[:space:]]" <<< "$INS" || { echo "EKSIK KEXT: $b"; miss=1; }
done
if [ "$miss" != 0 ]; then
  echo "HATA: Yeni AuxKC'de eksik kext var. Geri alındı, hiçbir şey değişmedi."
  rm -f "$NEW_KC"
  restore_all
  exit 1
fi

mv -f "$NEW_KC" "$KC"
echo "✓ AuxKC güncellendi ve tüm üçüncü parti kextler doğrulandı."

echo "=== [4/4] Metal Plugin ve Açılış Servisi güncelleniyor ==="
cp "$NEWPL" "$PL.new"
chown root:wheel "$PL.new"
chmod 755 "$PL.new"
mv -f "$PL.new" "$PL"
xattr -cr "$GB" 2>/dev/null || true
codesign -s - -f "$GB" >/dev/null 2>&1 || true
codesign -v "$GB" || echo "UYARI: NVMTLDriver.bundle imzası doğrulanamadı"
NEWVK="$OUTROOT/mesa/libvulkan_intel.dylib"
if [ -f "$NEWVK" ] && grep -a -q "XEMTL_PTR_PUSH" "$NEWVK"; then
  cp "$NEWVK" "$VK.new"
  chown root:wheel "$VK.new"
  chmod 755 "$VK.new"
  mv -f "$VK.new" "$VK"
  echo "✓ Mesa ANV libvulkan_intel.dylib (Yama 0033 pointer-push) kuruldu."
fi

if [ -f "$D/xegfx-autostart.sh" ] || [ -f /Library/LaunchDaemons/org.local.xegfx-autostart.plist ]; then
  cp "$HERE/xegfx-autostart.sh" "$D/xegfx-autostart.sh"
  chown root:wheel "$D/xegfx-autostart.sh"
  chmod 755 "$D/xegfx-autostart.sh"
fi
rm -f "$D/autostart.disabled" "$D/autostart.failed" "$D/autostart.inprogress"
touch "$D/akici"

chown "$USER_NAME" "$LOG" 2>/dev/null || true
echo ""
echo "====================================================================="
echo "  ✓ KURULUM TAMAMLANDI! (XeGfx SLPC derlendi mi: $BUILT_XEGFX)"
echo "====================================================================="
echo "  Şimdi Mac'i yeniden başlatın (sudo reboot)."
echo "  Açılıp giriş yaptıktan sonra ölçüm ve 120 Hz doğrulaması için:"
echo "    sudo bash scripts/xegfx-performans-kur.sh test"
echo "    sudo bash scripts/xegfx-tam-teshis.sh"
echo ""
echo "  Sorun olursa tek komutla geri alma:"
echo "    sudo bash scripts/xegfx-performans-kur.sh geri"
echo "====================================================================="
