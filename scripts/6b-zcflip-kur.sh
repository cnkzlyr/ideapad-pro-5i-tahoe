#!/bin/bash
# Zero-copy flip derlemesini kurar: SADECE XeGfx.kext + XeGfxAccel.kext degisir (AGDC, IntelFB, plugin, kutuphaneler ayni kalir).
# Eski kextler ve AuxKC yedeklenir. Yeni AuxKC once yan dosyaya derlenir, eski koleksiyondaki her 3. parti kext
# yenisinde var mi diye kontrol edilir, ancak sonra yerine konur. Etkisi icin yeniden baslatma gerekir.
# Kullanim:  sudo bash scripts/6b-zcflip-kur.sh          (kur)
#            sudo bash scripts/6b-zcflip-kur.sh geri     (son yedege don)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin"; exit 1; }
U=/Users/${SUDO_USER:-mac}
EXT=/Library/Extensions; KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KB=/System/Library/KernelCollections/BootKernelExtensions.kc; KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
NEWCORE=$U/src/WTLIntelGfx/out/XeGfx.kext
NEWACC=$U/src/XeGfx-build-new/kexts/XeGfxAccel/26/XeGfxAccel.kext
ROOTBK=/Library/XeGfx

if [ "${1:-}" = geri ]; then
  BK=$(ls -dt $ROOTBK/zcflip-backup-* 2>/dev/null | head -1); [ -n "$BK" ] || { echo "Yedek yok"; exit 1; }
  echo "Geri yukleniyor: $BK"
  for k in XeGfx XeGfxAccel; do rm -rf "$EXT/$k.kext"; ditto "$BK/$k.kext" "$EXT/$k.kext"; done
  cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"
  echo "Eski kextler ve AuxKC geri yuklendi. Yeniden baslatin."; exit 0
fi

kmutil showloaded --list-only 2>/dev/null | grep -q 'org.watchthelight.XeGfx ' && { echo "XeGfx su an yuklu. Once yeniden baslatin (XeGfx yuklenmeden), sonra kurun."; exit 1; }
[ -d "$NEWCORE" ] && [ -d "$NEWACC" ] || { echo "Yeni derleme eksik: $NEWCORE / $NEWACC"; exit 1; }
strings "$NEWACC/Contents/MacOS/XeGfxAccel" | grep -c 'zero-copy flip' >/dev/null || { echo "XeGfxAccel flip kodu icermiyor"; exit 1; }

BK=$ROOTBK/zcflip-backup-$(date +%Y%m%d-%H%M%S); mkdir -p "$BK"
cp -p "$KC" "$BK/"; for k in XeGfx XeGfxAccel; do ditto "$EXT/$k.kext" "$BK/$k.kext"; done
echo "Yedek: $BK"
OLD=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}' || true)

for k in XeGfx XeGfxAccel; do
  SRC=$NEWCORE; [ $k = XeGfxAccel ] && SRC=$NEWACC
  rm -rf "$EXT/$k.kext.new"; ditto "$SRC" "$EXT/$k.kext.new"
  find "$EXT/$k.kext.new" -name '._*' -delete
  chown -R root:wheel "$EXT/$k.kext.new"; chmod -R 755 "$EXT/$k.kext.new"
  rm -rf "$EXT/$k.kext"; mv "$EXT/$k.kext.new" "$EXT/$k.kext"
done

NEW="$KC.zcflip-new"; rm -f "$NEW"
if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW" -z > "$BK/kmutil.log" 2>&1; then
  echo "HATA: AuxKC derlenemedi (log $BK/kmutil.log). Eski kextler geri konuyor."
  for k in XeGfx XeGfxAccel; do rm -rf "$EXT/$k.kext"; ditto "$BK/$k.kext" "$EXT/$k.kext"; done; exit 1
fi
INS=$(kmutil inspect -a x86_64 -A "$NEW" 2>/dev/null)
miss=0; for b in $OLD; do printf '%s\n' "$INS" | grep -q "^$b[[:space:]]" || { echo "EKSIK: $b"; miss=1; }; done
if [ $miss = 1 ]; then
  echo "HATA: yeni koleksiyonda eksik kext var. Eski kextler geri konuyor, AuxKC degismedi."
  rm -f "$NEW"; for k in XeGfx XeGfxAccel; do rm -rf "$EXT/$k.kext"; ditto "$BK/$k.kext" "$EXT/$k.kext"; done; exit 1
fi
mv -f "$NEW" "$KC"
printf '%s\n' "$INS" | grep -E 'watchthelight' | cut -f1-2
echo "Kuruldu. Yeniden baslatin; sonra 5-xegfx-test.sh + 6-xegfx-arm.sh, ardindan:  sudo sysctl -w debug.nvaccel_iop_zcflip=1"
echo "Geri almak icin: sudo bash $0 geri"
