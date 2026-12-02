#!/bin/bash
# 120 Hz: TEK KOMUT.  sudo bash scripts/xegfx-120hz.sh
#  1. calistirma: yeni XeGfxAccel + XeGfxIntelFB'yi (yedekli) kurar, Mac 10 sn sonra yeniden baslar (TEK yeniden baslatma).
#  2. calistirma (acilista GPU otomatik devreye girdikten sonra): ekrani 120 Hz'e alir ve sorar.
#     20 sn icinde "e" yazilmazsa kendiliginden 60 Hz'e doner (ekran bozulursa hicbir sey yapmayin, bekleyin).
#     "e" derseniz her acilista otomatik 120 Hz olur.
#  Geri al: sudo bash scripts/xegfx-120hz.sh geri   (60 Hz'e doner, otomatik 120 Hz kapanir)
#  Surucu yedegine don: sudo bash scripts/xegfx-120hz.sh surucu-geri  (sonra yeniden baslatin)
set -u
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin: sudo bash $0"; exit 1; }
U=/Users/${SUDO_USER:-mac}; EXT=/Library/Extensions; D=/Library/XeGfx
KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KB=/System/Library/KernelCollections/BootKernelExtensions.kc; KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
NEWACC=$U/src/XeGfx-build-new/kexts/XeGfxAccel/26/XeGfxAccel.kext
NEWFB=$U/src/XeGfx-build-new/kexts/XeGfxIntelFB/XeGfxIntelFB/XeGfxIntelFB.kext/Contents/MacOS/XeGfxIntelFB
mkdir -p "$D"; LOG=$U/xegfx-test-logs/120hz-$(date +%Y%m%d-%H%M%S).log; mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1

case "${1:-}" in
  geri) sysctl -w debug.nvaccel_xe_vtotal=0 2>/dev/null; rm -f "$D/hz120"; echo "60 Hz. Otomatik 120 Hz kapatildi."; exit 0;;
  surucu-geri)
    BK=$(ls -dt $D/hz120-backup-* 2>/dev/null | head -1); [ -n "$BK" ] || { echo "Yedek yok"; exit 1; }
    for k in XeGfxAccel XeGfxIntelFB; do rm -rf "$EXT/$k.kext"; ditto "$BK/$k.kext" "$EXT/$k.kext"; done
    cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"; rm -f "$D/hz120"; echo "Eski suruculer geri yuklendi: $BK. Yeniden baslatin."; exit 0;;
esac

# imzalama ikiliyi degistirir: karsilastirma LC_UUID ile (imzadan etkilenmez)
uuid() { otool -l "$1" 2>/dev/null | awk '/LC_UUID/{getline;getline;print $2; exit}'; }
need_install=0
[ "$(uuid "$NEWACC/Contents/MacOS/XeGfxAccel")" = "$(uuid "$EXT/XeGfxAccel.kext/Contents/MacOS/XeGfxAccel")" ] || need_install=1
[ "$(uuid "$NEWFB")" = "$(uuid "$EXT/XeGfxIntelFB.kext/Contents/MacOS/XeGfxIntelFB")" ] || need_install=1

if [ $need_install = 1 ]; then
  [ -f "$NEWFB" ] && strings "$NEWACC/Contents/MacOS/XeGfxAccel" | grep -q nvaccel_xe_vtotal || { echo "Yeni derleme eksik."; exit 1; }
  BK=$D/hz120-backup-$(date +%Y%m%d-%H%M%S); mkdir -p "$BK"
  cp -p "$KC" "$BK/"; for k in XeGfxAccel XeGfxIntelFB; do ditto "$EXT/$k.kext" "$BK/$k.kext"; done
  echo "Yedek: $BK"
  OLD=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}')
  restore() { for k in XeGfxAccel XeGfxIntelFB; do rm -rf "$EXT/$k.kext"; ditto "$BK/$k.kext" "$EXT/$k.kext"; done; }
  # Accel: yeni bundle. IntelFB: kurulu bundle (Info.plist'i ozel) korunur, sadece ikili degisir.
  rm -rf "$EXT/XeGfxAccel.kext.new"; ditto "$NEWACC" "$EXT/XeGfxAccel.kext.new"
  rm -rf "$EXT/XeGfxIntelFB.kext.new"; ditto "$EXT/XeGfxIntelFB.kext" "$EXT/XeGfxIntelFB.kext.new"
  cp "$NEWFB" "$EXT/XeGfxIntelFB.kext.new/Contents/MacOS/XeGfxIntelFB"
  codesign -s - -f "$EXT/XeGfxIntelFB.kext.new" >/dev/null 2>&1 || true
  for k in XeGfxAccel XeGfxIntelFB; do
    find "$EXT/$k.kext.new" -name '._*' -delete; chown -R root:wheel "$EXT/$k.kext.new"; chmod -R 755 "$EXT/$k.kext.new"
    rm -rf "$EXT/$k.kext"; mv "$EXT/$k.kext.new" "$EXT/$k.kext"
  done
  NEW="$KC.hz120-new"; rm -f "$NEW"
  if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW" -z > "$BK/kmutil.log" 2>&1; then
    echo "HATA: AuxKC derlenemedi ($BK/kmutil.log). Eski suruculer geri konuldu, hicbir sey degismedi."; restore; exit 1
  fi
  INS=$(kmutil inspect -a x86_64 -A "$NEW" 2>/dev/null); miss=0
  for b in $OLD; do printf '%s\n' "$INS" | grep -q "^$b[[:space:]]" || { echo "EKSIK: $b"; miss=1; }; done
  [ $miss = 0 ] || { echo "HATA: yeni koleksiyonda eksik kext. Geri alindi, hicbir sey degismedi."; rm -f "$NEW"; restore; exit 1; }
  mv -f "$NEW" "$KC"
  # otomatik baslatmayi 120 Hz destekli surumle guncelle
  [ -f "$D/xegfx-autostart.sh" ] && { cp "$(cd "$(dirname "$0")" && pwd)/xegfx-autostart.sh" "$D/xegfx-autostart.sh"; chown root:wheel "$D/xegfx-autostart.sh"; chmod 755 "$D/xegfx-autostart.sh"; }
  echo
  echo "Kuruldu. Mac 10 sn sonra yeniden baslayacak."
  echo "Acilinca giris ekraninda ekran bir kez kararana kadar bekleyin, giris yapin, sonra AYNI komutu tekrar calistirin:"
  echo "  sudo bash $0"
  sync; sleep 10; shutdown -r now; exit 0
fi

# --- test ---
if [ "$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)" = 0 ]; then
  cp "$(cd "$(dirname "$0")" && pwd)/xegfx-autostart.sh" "$D/xegfx-autostart.sh"; chown root:wheel "$D/xegfx-autostart.sh"; chmod 755 "$D/xegfx-autostart.sh"
  rm -f "$D/autostart.disabled" "$D/autostart.failed" "$D/autostart.inprogress"; touch "$D/autostart.ok"
  nohup bash "$D/xegfx-autostart.sh" >/dev/null 2>&1 </dev/null & disown
  echo "GPU devreye aliniyor (arka planda, ~1 dk). Ekran bir kez 2-3 sn kararacak, Claude/Terminal kapanacak."
  echo "Sonra AYNI komutu tekrar calistirin: 120 Hz testi yapilir.  sudo bash $0"; exit 0
fi
sysctl debug.nvaccel_xe_vtotal >/dev/null 2>&1 || { echo "120 Hz ayari yok (surucu yuklu degil?)."; exit 1; }
echo "120 Hz'e geciliyor. Ekran bozulur/kararirsa HICBIR SEY YAPMAYIN: 20 sn sonra kendiliginden 60 Hz'e doner."
sync; sleep 1
sysctl -w debug.nvaccel_xe_vtotal=1920 || { echo "Yazilamadi, 60 Hz'de kalindi."; exit 1; }
fc() { sysctl -w debug.nvaccel_mmio_addr=$((0x70040)) >/dev/null; sysctl -x debug.nvaccel_mmio_win | sed 's/.*Dump:0x//' | cut -c1-8; }
x=$(fc); t0=$(perl -MTime::HiRes=time -e 'print time'); sleep 1; y=$(fc); t1=$(perl -MTime::HiRes=time -e 'print time')
echo "Olculen yenileme: $(perl -e '($a,$b,$t0,$t1)=@ARGV; sub u32{unpack("V",pack("H8",$_[0]))} printf "%.1f Hz",(u32($b)-u32($a))/($t1-$t0)' $x $y $t0 $t1)"
a=""; read -r -t 20 -p "Ekran 120 Hz'de duzgun mu? Duzgunse 20 sn icinde 'e' yazip Enter: " a
if [ "$a" = e ]; then
  touch "$D/hz120"; echo "Tamam: 120 Hz acik, her acilista otomatik."
  echo "Geri almak icin: sudo bash $0 geri"
else
  sysctl -w debug.nvaccel_xe_vtotal=0 >/dev/null; echo; echo "Onay gelmedi, 60 Hz'e donuldu."
fi
echo "Log: $LOG"
