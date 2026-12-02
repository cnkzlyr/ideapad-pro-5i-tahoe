#!/bin/bash
# TEK KOMUT: sudo bash scripts/xegfx-hepsi.sh
# Soru sormaz. Durumu kendi anlar:
#  - Yeni XeGfxAccel derlemesi kurulu degilse: kurar (yedekli) ve Mac'i 10 sn sonra yeniden baslatir.
#    Acildiktan sonra AYNI komutu tekrar calistirin.
#  - Kuruluysa: XeGfx yukle -> asama 1-7 -> AGDC/arming -> zero-copy flip ac -> WindowServer'i GPU'da baslat.
# Herhangi bir adim hata verirse durur, WindowServer'a dokunmaz.
set -u
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin: sudo bash $0"; exit 1; }
U=/Users/${SUDO_USER:-mac}; S=$(cd "$(dirname "$0")" && pwd)
LOG="$U/xegfx-test-logs/hepsi-$(date +%Y%m%d-%H%M%S).log"; mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1
echo "Log: $LOG"

NEWACC=$U/src/XeGfx-build-new/kexts/XeGfxAccel/26/XeGfxAccel.kext/Contents/MacOS/XeGfxAccel
CURACC=/Library/Extensions/XeGfxAccel.kext/Contents/MacOS/XeGfxAccel
NEWCORE=$U/src/WTLIntelGfx/out/XeGfx.kext/Contents/MacOS/XeGfx
CURCORE=/Library/Extensions/XeGfx.kext/Contents/MacOS/XeGfx
loaded() { kmutil showloaded --list-only 2>/dev/null | grep -q 'org.watchthelight.XeGfx '; }

# 1) Kurulum gerekiyor mu?
if { [ -f "$NEWACC" ] && ! cmp -s "$NEWACC" "$CURACC"; } || { [ -f "$NEWCORE" ] && ! cmp -s "$NEWCORE" "$CURCORE"; }; then
  if loaded; then
    echo "Yeni surucu kurulacak ama XeGfx su an yuklu. Mac 10 sn sonra yeniden baslayacak."
    echo "Acilinca hicbir sey yapmadan ayni komutu tekrar calistirin:  sudo bash $0"
    sync; sleep 10; shutdown -r now; exit 0
  fi
  echo "=== Yeni XeGfx surucusu kuruluyor"
  bash "$S/6b-zcflip-kur.sh" || { echo "KURULUM HATASI - hicbir sey degismedi."; exit 1; }
  echo "Kuruldu. Mac 10 sn sonra yeniden baslayacak. Acilinca ayni komutu tekrar calistirin:  sudo bash $0"
  sync; sleep 10; shutdown -r now; exit 0
fi

# 2) Yukle + asamalar
if ! loaded; then echo "=== XeGfx yukleniyor"; kmutil load -b org.watchthelight.XeGfx || { echo "YUKLENEMEDI"; exit 1; }; fi
sync; sysctl -w debug.xegfx_wdog=60 >/dev/null 2>&1 || true
cur=$(sysctl -n debug.xegfx_stage 2>/dev/null || echo 0)
for s in 1 2 3 4 5 6 7; do
  [ "$cur" -ge "$s" ] 2>/dev/null && continue
  echo "=== Asama $s"; sync
  sysctl -w debug.xegfx_stage=$s >/dev/null || { echo "ASAMA $s HATA. Durduruldu."; exit 1; }
  sleep 2
done
[ "$(sysctl -n debug.xegfx_stage)" = 7 ] || { echo "Asama 7'ye ulasilamadi."; exit 1; }
ioreg -w0 -r -c XeGfxResident -l 2>/dev/null | grep -E '"XeGfx(Gt|Exec)" = ' | cut -c1-200

# 3) Arming (zaten armed ise atlanir)
if [ "$(sysctl -n debug.nvaccel_heads_piped 2>/dev/null || echo 0)" = 0 ]; then
  echo "=== AGDC + arming"
  sysctl -w debug.xegfx_agdc=1 >/dev/null
  A=0; for _ in 1 2 3 4 5; do A=$(sysctl -n debug.xegfx_agdc 2>/dev/null || echo 0); [ "$A" = 1 ] && break; sleep 1; done
  [ "$A" = 1 ] || { echo "AGDC acilamadi. WindowServer'a dokunulmadi."; exit 1; }
  sysctl -w debug.xegfx_agdc_k5=1 >/dev/null
  sysctl -w debug.nvaccelfb=1 >/dev/null || { echo "nvaccelfb yazilamadi."; exit 1; }
  sleep 1; sysctl -w debug.nvaccelfb=3 >/dev/null; sysctl -w debug.nvaccel_iop=1 >/dev/null || true
fi
P=$(sysctl -n debug.nvaccel_heads_piped 2>/dev/null || echo 0)
[ "$P" != 0 ] || { echo "Display pipe baglanmadi. WindowServer'a dokunulmadi."; exit 1; }

# 4) Zero-copy flip: varsayilan KAPALI (bu makinede WindowServer'i durduruyor). Denemek icin: ... xegfx-hepsi.sh flip
if [ "${1:-}" = flip ]; then sysctl -w debug.nvaccel_iop_zcflip=1 debug.nvaccel_iop_zc_nowait=1 >/dev/null 2>&1 && echo "Zero-copy flip ACIK (beklemesiz)."; else sysctl -w debug.nvaccel_iop_zcflip=0 >/dev/null 2>&1; echo "Zero-copy flip kapali (kopyalama yolu)."; fi
# Zaten GPU'daysa WindowServer'i bosuna yeniden baslatma
if [ "$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)" -gt 0 ]; then echo "Masaustu zaten GPU'da. WindowServer yeniden baslatilmadi."; exit 0; fi

# 5) WindowServer'i GPU'da yeniden baslat (90 sn crash-loop korumasi ile)
AL=/Library/GPUBundles/nvmtl-allow.txt; cp -p "$AL" "$AL.bak-arm" 2>/dev/null || true
cat > /tmp/xegfx-ws-guard.sh <<'GUARD'
#!/bin/bash
AL=/Library/GPUBundles/nvmtl-allow.txt
last=$(pgrep -x WindowServer | head -1); starts=0
for _ in $(seq 1 90); do
  sleep 1; now=$(pgrep -x WindowServer | head -1)
  if [ -n "$now" ] && [ "$now" != "$last" ]; then starts=$((starts+1)); last=$now; fi
  if [ $starts -gt 2 ]; then sysctl -w debug.nvaccel_iop_zcflip=0; printf '# crash-loop guard\n-WindowServer\n' > "$AL"; echo "guard tetiklendi $(date)" >> /tmp/xegfx-ws-guard.log; exit 0; fi
done
GUARD
nohup bash /tmp/xegfx-ws-guard.sh >/dev/null 2>&1 </dev/null & disown || true
echo "WindowServer yeniden baslatiliyor - ekran 2-3 sn kararacak, tekrar giris yapin. Sonra Claude'a yazin."
sync; sleep 2
old=$(pgrep -x WindowServer | head -1)
killall -9 WindowServer || true
sleep 4
[ "$(pgrep -x WindowServer | head -1)" != "$old" ] || launchctl kickstart -k system/com.apple.WindowServer || true
