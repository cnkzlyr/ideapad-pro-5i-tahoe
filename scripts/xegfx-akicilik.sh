#!/bin/bash
# AKICILIK (kare/sn darbogazi): TEK KOMUT.  sudo bash scripts/xegfx-akicilik.sh
# Sorun: WindowServer her karede GPU'nun bitmesini kendisi bekliyordu (waitUntilCompleted) -> ~25-35 kare/sn.
# Cozum: Metal plugin her kare icin "bitti" isaretini XeGfxAccel'e yollar, ekran cevirme ayri bir is parcaciginda
#        GPU bitince yapilir; WindowServer hic beklemez (ArrowWhatever 0024/0026 fikri, yama 0007).
#  1. calistirma: yeni XeGfxAccel + Metal plugin'i (yedekli) kurar, Mac 10 sn sonra yeniden baslar (TEK yeniden baslatma).
#     Yeni mod kapali gelir: yeniden baslayinca her sey eskisi gibidir.
#  2. calistirma: once eski modda, sonra yeni modda 6'sar sn kare/sn olcer (bu sirada bir pencereyi surukleyin),
#     sonra sorar. 20 sn icinde "e" yazilmazsa eski moda doner. "e" derseniz her acilista yeni mod.
#  Geri al:  sudo bash scripts/xegfx-akicilik.sh geri          (eski mod, yeniden baslatma yok)
#  Surucu:   sudo bash scripts/xegfx-akicilik.sh surucu-geri   (eski surucu+plugin, sonra yeniden baslatin)
#  Acil durum (ekran donarsa, SSH ya da baska bir oturumdan):  sudo sysctl -w debug.nvaccel_surface_gpu_on=0
set -u
[ "$(id -u)" = 0 ] || { echo "Basina sudo ekleyin: sudo bash $0"; exit 1; }
U=/Users/${SUDO_USER:-mac}; HERE=$(cd "$(dirname "$0")" && pwd)
EXT=/Library/Extensions; D=/Library/XeGfx; GB=/Library/GPUBundles/NVMTLDriver.bundle
PL=$GB/Contents/MacOS/NVMTLDriver
KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KB=/System/Library/KernelCollections/BootKernelExtensions.kc; KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
NEWACC=$U/src/XeGfx-build-new/kexts/XeGfxAccel/26/XeGfxAccel.kext
NEWPL=$U/src/XeGfx-build-new/plugin/NVMTLDriver
mkdir -p "$D"; LOG=$U/xegfx-test-logs/akicilik-$(date +%Y%m%d-%H%M%S).log; mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1

case "${1:-}" in
  geri) sysctl -w debug.nvaccel_surface_gpu_on=0 >/dev/null 2>&1; rm -f "$D/akici"; echo "Eski mod. Otomatik akici mod kapatildi."; exit 0;;
  surucu-geri)
    BK=$(ls -dt $D/akici-backup-* 2>/dev/null | head -1); [ -n "$BK" ] || { echo "Yedek yok"; exit 1; }
    rm -rf "$EXT/XeGfxAccel.kext"; ditto "$BK/XeGfxAccel.kext" "$EXT/XeGfxAccel.kext"
    cp -p "$BK/NVMTLDriver" "$PL"; codesign -s - -f "$GB" >/dev/null 2>&1
    cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"; rm -f "$D/akici"
    echo "Eski surucu ve plugin geri yuklendi: $BK. Yeniden baslatin."; exit 0;;
esac

# imzalama ikiliyi degistirir: karsilastirma LC_UUID ile
uuid() { otool -l "$1" 2>/dev/null | awk '/LC_UUID/{getline;getline;print $2; exit}'; }
need_install=0
[ "$(uuid "$NEWACC/Contents/MacOS/XeGfxAccel")" = "$(uuid "$EXT/XeGfxAccel.kext/Contents/MacOS/XeGfxAccel")" ] || need_install=1
[ "$(uuid "$NEWPL")" = "$(uuid "$PL")" ] || need_install=1

if [ $need_install = 1 ]; then
  strings "$NEWACC/Contents/MacOS/XeGfxAccel" | grep -q nvaccel_iop_xe_async && strings "$NEWPL" | grep -q 'XGDR selector 1' \
    || { echo "Yeni derleme eksik."; exit 1; }
  BK=$D/akici-backup-$(date +%Y%m%d-%H%M%S); mkdir -p "$BK"
  cp -p "$KC" "$BK/"; ditto "$EXT/XeGfxAccel.kext" "$BK/XeGfxAccel.kext"; cp -p "$PL" "$BK/NVMTLDriver"
  echo "Yedek: $BK"
  OLD=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}')
  restore() { rm -rf "$EXT/XeGfxAccel.kext"; ditto "$BK/XeGfxAccel.kext" "$EXT/XeGfxAccel.kext"; }
  rm -rf "$EXT/XeGfxAccel.kext.new"; ditto "$NEWACC" "$EXT/XeGfxAccel.kext.new"
  find "$EXT/XeGfxAccel.kext.new" -name '._*' -delete; chown -R root:wheel "$EXT/XeGfxAccel.kext.new"; chmod -R 755 "$EXT/XeGfxAccel.kext.new"
  rm -rf "$EXT/XeGfxAccel.kext"; mv "$EXT/XeGfxAccel.kext.new" "$EXT/XeGfxAccel.kext"
  NEW="$KC.akici-new"; rm -f "$NEW"
  if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW" -z > "$BK/kmutil.log" 2>&1; then
    echo "HATA: AuxKC derlenemedi ($BK/kmutil.log). Eski surucu geri konuldu, hicbir sey degismedi."; restore; exit 1
  fi
  INS=$(kmutil inspect -a x86_64 -A "$NEW" 2>/dev/null); miss=0
  for b in $OLD; do printf '%s\n' "$INS" | grep -q "^$b[[:space:]]" || { echo "EKSIK: $b"; miss=1; }; done
  [ $miss = 0 ] || { echo "HATA: yeni koleksiyonda eksik kext. Geri alindi, hicbir sey degismedi."; rm -f "$NEW"; restore; exit 1; }
  mv -f "$NEW" "$KC"
  # plugin: yalniz bundle icindeki ikili degisir (Info.plist, allow listesi ayni)
  cp "$NEWPL" "$PL.new"; chown root:wheel "$PL.new"; chmod 755 "$PL.new"; mv -f "$PL.new" "$PL"
  xattr -cr "$GB"; codesign -s - -f "$GB" >/dev/null 2>&1; codesign -v "$GB" || echo "UYARI: plugin imzasi dogrulanamadi"
  # acilis servisi: akici mod yalniz onaydan sonra acilir
  rm -f "$D/akici"
  [ -f "$D/xegfx-autostart.sh" ] && { cp "$HERE/xegfx-autostart.sh" "$D/xegfx-autostart.sh"; chown root:wheel "$D/xegfx-autostart.sh"; chmod 755 "$D/xegfx-autostart.sh"; }
  echo
  echo "Kuruldu. Mac 10 sn sonra yeniden baslayacak."
  echo "Acilinca giris ekraninda ekran bir kez kararana kadar bekleyin, giris yapin, sonra AYNI komutu tekrar calistirin:"
  echo "  sudo bash $0"
  sync; sleep 10; shutdown -r now; exit 0
fi

# --- test ---
if [ "$(sysctl -n debug.nvaccel_iop_ok 2>/dev/null || echo 0)" = 0 ]; then
  cp "$HERE/xegfx-autostart.sh" "$D/xegfx-autostart.sh"; chown root:wheel "$D/xegfx-autostart.sh"; chmod 755 "$D/xegfx-autostart.sh"
  rm -f "$D/autostart.disabled" "$D/autostart.failed" "$D/autostart.inprogress"; touch "$D/autostart.ok"
  nohup bash "$D/xegfx-autostart.sh" >/dev/null 2>&1 </dev/null & disown
  echo "GPU devreye aliniyor (arka planda, ~1 dk). Ekran bir kez 2-3 sn kararacak, Claude/Terminal kapanacak."
  echo "Sonra AYNI komutu tekrar calistirin.  sudo bash $0"; exit 0
fi
sysctl debug.nvaccel_iop_xe_async >/dev/null 2>&1 || { echo "Yeni surucu yuklu degil (nvaccel_iop_xe_async yok). Yeniden baslattiniz mi?"; exit 1; }
[ "$(sysctl -n debug.nvaccel_iop_zcflip)" = 1 ] || sysctl -w debug.nvaccel_iop_zcflip=1 debug.nvaccel_iop_zc_nowait=1 >/dev/null
sysctl -w debug.nvaccel_iop_xe_async=1 >/dev/null

n() { sysctl -n "$1" 2>/dev/null || echo 0; }
olc() {   # 6 sn: ekrana giden kare/sn, isaret sayisi, iscinin cevirdigi kare
  local f0 m0 a0 d0 t0 f1 m1 a1 d1 t1
  f0=$(n debug.nvaccel_iop_ok); m0=$(n debug.nvaccel_surface_gpu_marks); a0=$(n debug.nvaccel_iop_xe_async_flips); d0=$(n debug.nvaccel_iop_xe_async_drop)
  t0=$(perl -MTime::HiRes=time -e 'print time'); sleep 6; t1=$(perl -MTime::HiRes=time -e 'print time')
  f1=$(n debug.nvaccel_iop_ok); m1=$(n debug.nvaccel_surface_gpu_marks); a1=$(n debug.nvaccel_iop_xe_async_flips); d1=$(n debug.nvaccel_iop_xe_async_drop)
  perl -e '($f,$m,$a,$d,$t)=@ARGV; printf "%.1f kare/sn  (isaret %d, iscide cevrilen %d, atlanan %d)\n",$f/$t,$m,$a,$d' \
    $((f1-f0)) $((m1-m0)) $((a1-a0)) $((d1-d0)) "$(perl -e "print $t1-$t0")"
}
echo "Simdi 15 sn boyunca bir pencereyi (ornegin Finder) ekranda durmadan surukleyin."
echo "3..."; sleep 1; echo "2..."; sleep 1; echo "1..."; sleep 1
sysctl -w debug.nvaccel_surface_gpu_on=0 >/dev/null; sleep 1
echo "Eski mod: $(olc)"
sysctl -w debug.nvaccel_surface_gpu_on=1 >/dev/null; sleep 2   # plugin her saniye yeniden sorar
echo "Yeni mod: $(olc)"
fails=$(n debug.nvaccel_iop_xe_async_fail); asy=$(n debug.nvaccel_iop_xe_async)
echo "Isci hatasi: $fails, isci acik: $asy, zaman asimi: $(n debug.nvaccel_surface_gpu_timeouts)"
if [ "$(n debug.nvaccel_surface_gpu_marks)" = 0 ]; then
  echo "Plugin isaret gondermiyor (WindowServer eski plugin'i kullaniyor olabilir). Eski moda donuldu."
  sysctl -w debug.nvaccel_surface_gpu_on=0 >/dev/null; exit 1
fi
a=""; read -r -t 20 -p "Yeni mod daha akici ve ekran duzgun mu? Oyleyse 20 sn icinde 'e' yazip Enter: " a
if [ "$a" = e ]; then
  touch "$D/akici"; echo "Tamam: akici mod acik, her acilista otomatik."
  echo "Geri almak icin: sudo bash $0 geri"
else
  sysctl -w debug.nvaccel_surface_gpu_on=0 >/dev/null; echo; echo "Onay gelmedi, eski moda donuldu."
fi
echo "Log: $LOG"
