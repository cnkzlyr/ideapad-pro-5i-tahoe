#!/bin/bash
# XeGfx (WTLIntelGfx) kademeli test - Arrow Lake-H 8086:7D51
# Her asamadan sonra durur, sonucu loglar. Panik olursa Mac XeGfx YUKLU OLMADAN yeniden acilir.
# Kullanim:  sudo bash scripts/5-xegfx-test.sh
set -u
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo bash $0"; exit 1; }

LOGDIR="/Users/${SUDO_USER:-mac}/xegfx-test-logs"; mkdir -p "$LOGDIR"
LOG="$LOGDIR/test-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee -a "$LOG") 2>&1
echo "Log: $LOG"
echo "macOS $(sw_vers -productVersion) $(sw_vers -buildVersion) | boot-args: $(sysctl -n kern.bootargs)"
pmset -g batt | grep -q 'AC Power' || echo "UYARI: Sarj aleti takili degil. Takmaniz onerilir."
echo "Acik islerinizi kaydedin: bir asama panik yapabilir (Mac yeniden baslar)."
read -r -p "Devam? (e/h) " a; [ "$a" = e ] || exit 0

dump() {  # sonucu ve log'un sonunu yazdir
  # bu surumde sonuclar sysctl'de degil, ioreg XeGfxResident dugumunde
  echo "--- results (ioreg):"
  ioreg -w0 -r -c XeGfxResident -l 2>/dev/null | grep -E '"XeGfx(Stage|Gt|Exec|Store|Post)" = ' | cut -c1-400
  sysctl debug.xegfx_spin 2>/dev/null
}

if kmutil showloaded --list-only 2>/dev/null | grep -q 'org.watchthelight.XeGfx '; then
  echo "XeGfx zaten yuklu."
else
  echo "=== kmutil load XeGfx"; kmutil load -b org.watchthelight.XeGfx || { echo "YUKLENEMEDI"; exit 1; }
fi
sync
sysctl -w debug.xegfx_wdog=60 2>/dev/null || true   # 60 sn'den uzun asama => kasitli panik (donma yerine)

for s in 1 2 3 4 5 6 7; do
  echo; echo "=================== ASAMA $s ==================="
  case $s in
    1) echo "shim kendi durumu (zararsiz)";;
    2) echo "GPU'ya salt-okunur bakis";;
    3) echo "PCI/DMA katmani";;
    4) echo "drm + i915 init (ekran kapali). 285H'de bir testcide -71 ile durdu - kritik asama";;
    5) echo "Her motorda kernel istegi (GuC + kesme)";;
    6) echo "GPU belleye yazar, CPU okur";;
    7) echo "GPU'yu Metal hizlandiriciya (XeGfxAccel) devret";;
  esac
  read -r -p "Asama $s calistirilsin mi? (e/h) " a; [ "$a" = e ] || { echo "Durduruldu."; dump; exit 0; }
  sync
  sysctl -w debug.xegfx_stage=$s; rc=$?
  sleep 2
  dump
  [ $rc -eq 0 ] || { echo "ASAMA $s HATA (rc=$rc). Durduruluyor."; exit 1; }
done

echo; echo "=================== METAL TESTI ==================="
ioreg -r -c IOAccelerator -d1 -w0 | grep -E '\+-o' | head
sudo -u "${SUDO_USER:-mac}" /usr/bin/swift - <<'E' 2>&1 | tail -5
import Metal
let d = MTLCopyAllDevices()
print("Metal aygit sayisi:", d.count)
for x in d { print(" -", x.name) }
E
echo
echo "Asama 1-7 bitti. Masaustunu GPU'ya almak icin WindowServer yeniden baslatilmali"
echo "(oturum kapanir, acik uygulamalar kapanir). Bunu Claude ile log'a baktiktan sonra yapin."
echo "Log: $LOG"
