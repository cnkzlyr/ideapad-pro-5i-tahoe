#!/bin/bash
set -euo pipefail

# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / 8086:7D51) — 120Hz / 60Hz Akicilik & HID Olcum/Duzeltme Araci
# Kullanim:
#   sudo bash scripts/xegfx-120hz-akicilik-fix.sh olcum
#   sudo bash scripts/xegfx-120hz-akicilik-fix.sh uygula
#   sudo bash scripts/xegfx-120hz-akicilik-fix.sh 60hz-kilit
#   sudo bash scripts/xegfx-120hz-akicilik-fix.sh geri

CMD="${1:-olcum}"
CONSOLE_USER="$(stat -f '%Su' /dev/console 2>/dev/null || echo "${SUDO_USER:-$USER}")"

run_as_user() {
  if [ "$(id -u)" -eq 0 ] && [ "$CONSOLE_USER" != "root" ]; then
    sudo -u "$CONSOLE_USER" "$@"
  else
    "$@"
  fi
}

measure_all() {
  echo "=== [1/3] Boot-args & Ekran Durumu ==="
  echo "boot-args: $(nvram boot-args 2>/dev/null || echo '(yok)')"
  system_profiler SPDisplaysDataType 2>/dev/null | grep -E "Chipset Model:|Resolution:|UI Looks like:|Refresh Rate:" || true

  echo ""
  echo "=== [2/3] XeGfx / Flip / GT Frekans Sysctl Durumu ==="
  for k in \
    debug.nvaccel_iop_zcflip \
    debug.nvaccel_iop_zc_nowait \
    debug.nvaccel_iop_zc_cache \
    debug.nvaccel_iop_xe_async_latch \
    debug.nvaccel_iop_xe_stats \
    debug.xegfx_gt_min \
    debug.xegfx_gt_act \
    debug.xegfx_agdc_k5_bgra \
    debug.xegfx_agdc_k5_colour; do
    sysctl "$k" 2>/dev/null || true
  done

  echo ""
  echo "=== [3/3] 5 Saniye Canli HID Olay Hizi Olcumu (Touchpad veya Fareyi Surekli Hareket Ettirin!) ==="
  if command -v python3 >/dev/null 2>&1; then
    run_as_user python3 - <<'PY'
import ctypes, time

cg = ctypes.CDLL('/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics')
cf = ctypes.CDLL('/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation')

kCGEventMouseMoved = 5
kCGEventLeftMouseDragged = 6
mask = (1 << kCGEventMouseMoved) | (1 << kCGEventLeftMouseDragged)

CB = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32, ctypes.c_void_p, ctypes.c_void_p)
times = []

@CB
def on_ev(proxy, etype, ev, ref):
    times.append(time.perf_counter())
    return ev

cg.CGEventTapCreate.argtypes = [ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint32, ctypes.c_uint64, CB, ctypes.c_void_p]
cg.CGEventTapCreate.restype = ctypes.c_void_p
cf.CFMachPortCreateRunLoopSource.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_long]
cf.CFMachPortCreateRunLoopSource.restype = ctypes.c_void_p
cf.CFRunLoopGetCurrent.restype = ctypes.c_void_p
cf.CFRunLoopAddSource.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p]
cf.CFRunLoopRunInMode.argtypes = [ctypes.c_void_p, ctypes.c_double, ctypes.c_bool]
kCFRunLoopDefaultMode = ctypes.c_void_p.in_dll(cf, 'kCFRunLoopDefaultMode')
kCFRunLoopCommonModes = ctypes.c_void_p.in_dll(cf, 'kCFRunLoopCommonModes')

tap = cg.CGEventTapCreate(0, 0, 1, mask, on_ev, None)
if not tap:
    print("UYARI: CGEventTap acilamadi (Terminal'e Erisilebilirlik/Input Monitoring izni verin).")
else:
    src = cf.CFMachPortCreateRunLoopSource(None, tap, 0)
    rl = cf.CFRunLoopGetCurrent()
    cf.CFRunLoopAddSource(rl, src, kCFRunLoopCommonModes)
    print("Olcum basladi (5 sn boyunca touchpad/fareyi hareket ettirin)...")
    cf.CFRunLoopRunInMode(kCFRunLoopDefaultMode, 5.0, False)
    if len(times) < 5:
        print(f"Yeterli hareket algilanmadi ({len(times)} olay).")
    else:
        dts = [(times[i] - times[i-1]) * 1000.0 for i in range(1, len(times)) if (times[i] - times[i-1]) < 0.2]
        dts.sort()
        dur = times[-1] - times[0]
        hz = len(dts) / dur if dur > 0 else 0
        p50 = dts[len(dts)//2]
        p95 = dts[int(len(dts)*0.95)]
        print(f"Sonuc: {len(dts)} olay / {dur:.2f}s => ~{hz:.1f} Hz | p50={p50:.2f} ms | p95={p95:.2f} ms")
        if hz < 70:
            print("TESHIS: HID olay hizi 70 Hz altinda! -vi2c-force-polling darboğazi olabilir; harici USB fare ile karsilastirin.")
        else:
            print("TESHIS: HID olay hizi akici (>=70 Hz). Takilma varsa GPU/Liquid Glass blur veya 58.5<->120Hz beat kontrol edin.")
PY
  else
    echo "python3 bulunamadi; HID olcumu atlandi."
  fi
}

apply_smoothness() {
  echo "=== [1/3] macOS Tahoe Liquid Glass Sefafflik/Blur Yuku Kapatiliyor ==="
  run_as_user defaults write com.apple.universalaccess reduceTransparency -bool true
  run_as_user defaults write com.apple.dock expose-animation-duration -float 0.12
  run_as_user defaults write -g NSAutomaticWindowAnimationsEnabled -bool false

  echo "=== [2/3] XeGfx / WindowServer Akicilik Sysctl Ayarlari Uygulaniyor ==="
  sysctl -w debug.nvaccel_iop_zcflip=1 2>/dev/null || true
  sysctl -w debug.nvaccel_iop_zc_nowait=1 2>/dev/null || true
  sysctl -w debug.nvaccel_iop_zc_cache=1 2>/dev/null || true
  sysctl -w debug.nvaccel_iop_xe_async_latch=1 2>/dev/null || true
  sysctl -w debug.xegfx_agdc_k5_bgra=1 2>/dev/null || true
  sysctl -w debug.xegfx_agdc_k5_colour=1 2>/dev/null || true
  sysctl -w debug.xegfx_gt_min=2350 2>/dev/null || true

  echo "=== [3/3] Guvenli nvmtl-allow.txt Kontrolu ==="
  if [ -f /Library/GPUBundles/nvmtl-allow.txt ]; then
    for proc in '!WindowServer' '!Terminal' '!Finder' '!Dock' '!System Settings' '!iconservicesagent' '!Spotlight'; do
      grep -qxF "$proc" /Library/GPUBundles/nvmtl-allow.txt || echo "$proc" >> /Library/GPUBundles/nvmtl-allow.txt
    done
    echo "  nvmtl-allow.txt dogrulandi (Safari/WebKit.GPU guvenlik nedeniyle haric)."
  fi

  echo "✓ Akicilik optimizasyonlari uygulandi. Degisikliklerin tam oturmasi icin Dock yenileniyor..."
  run_as_user killall Dock 2>/dev/null || true
  echo "Not: Gercek 120.00 Hz icin EFI boot-args icinde '-xe120hz' oldugundan emin olun (scripts/xegfx-performans-kur.sh 120hz-ac)."
}

lock_60hz() {
  echo "=== Sabit, Judder'siz 60 Hz Moduna Aliniyor ==="
  rm -f /Library/XeGfx/hz120 2>/dev/null || true
  if [ -f "$(dirname "$0")/xegfx-120hz.sh" ]; then
    bash "$(dirname "$0")/xegfx-120hz.sh" geri || true
  fi
  apply_smoothness
  echo "✓ 58.5<->120 Hz tempo uyumsuzlugu kapatildi, sabit 60 Hz + dusuk blur modu aktif."
}

revert_all() {
  echo "=== Varsayilan Ayarlara Donuluyor ==="
  run_as_user defaults delete com.apple.universalaccess reduceTransparency 2>/dev/null || true
  run_as_user defaults delete com.apple.dock expose-animation-duration 2>/dev/null || true
  run_as_user defaults delete -g NSAutomaticWindowAnimationsEnabled 2>/dev/null || true
  run_as_user killall Dock 2>/dev/null || true
  echo "✓ Arayuz ayarlari varsayilana donduruldu."
}

case "$CMD" in
  olcum) measure_all ;;
  uygula) apply_smoothness ;;
  60hz-kilit) lock_60hz ;;
  geri) revert_all ;;
  *) echo "Kullanim: $0 [olcum|uygula|60hz-kilit|geri]"; exit 1 ;;
esac
