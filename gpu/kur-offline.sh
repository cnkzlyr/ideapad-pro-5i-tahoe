#!/bin/bash
# Intel Arc (8086:7D51) GPU hizlandirmasini INTERNETSIZ kurar: bu depodaki hazir derlenmis kextler + Metal plugin.
# Derleme, MacPorts, kaynak indirme GEREKMEZ.
#
# Kurar:
#   /Library/Extensions/XeGfx.kext, XeGfxAccel.kext, XeGfxAGDC.kext, XeGfxIntelFB.kext
#   /Library/GPUBundles/ (NVMTLDriver.bundle Metal plugin, nvmtl/ Mesa ANV + libdrm, nvmtl-allow.txt)
#   /Library/XeGfx/xegfx-autostart.sh + /Library/LaunchDaemons/org.local.xegfx-autostart.plist (acilista otomatik GPU)
#   /usr/local/bin/xegfx-aktif-et.sh, xegfx-kaldir.sh
# AuxKC yeniden derlenir; eski koleksiyondaki tum 3. parti kextler yenisinde var mi diye kontrol edilir, yoksa geri alinir.
# Eski dosyalar /Library/XeGfx/offline-backup-<tarih> altina yedeklenir.
#
# Kullanim:  sudo bash gpu/kur-offline.sh          (kur, sonra yeniden baslat)
#            sudo bash gpu/kur-offline.sh geri     (son yedege don, sonra yeniden baslat)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo bash $0"; exit 1; }
HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/.." && pwd)
EXT=/Library/Extensions; GB=/Library/GPUBundles; D=/Library/XeGfx
KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KB=/System/Library/KernelCollections/BootKernelExtensions.kc; KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
KEXTS="XeGfx XeGfxAccel XeGfxAGDC XeGfxIntelFB"
mkdir -p "$D"

if [ "${1:-}" = geri ]; then
  BK=$(ls -dt $D/offline-backup-* 2>/dev/null | head -1); [ -n "$BK" ] || { echo "Yedek yok"; exit 1; }
  for k in $KEXTS; do rm -rf "$EXT/$k.kext"; [ -d "$BK/$k.kext" ] && ditto "$BK/$k.kext" "$EXT/$k.kext"; done
  [ -d "$BK/GPUBundles" ] && { rm -rf "$GB"; ditto "$BK/GPUBundles" "$GB"; }
  [ -f "$BK/AuxiliaryKernelExtensions.kc" ] && cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"
  echo "Geri yuklendi: $BK. Yeniden baslatin."; exit 0
fi

[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 26 ] || echo "UYARI: macOS 26 (Tahoe) icin derlendi."
ioreg -r -d1 -c IOPCIDevice -w0 | grep -q '"device-id" = <517d0000>' || echo "UYARI: 8086:7D51 iGPU bulunamadi; bu paket o GPU icin."
kmutil showloaded --list-only 2>/dev/null | grep -q 'org.watchthelight.XeGfx ' && echo "Not: XeGfx su an yuklu; yeni surum yeniden baslatinca gecerli olur."

BK=$D/offline-backup-$(date +%Y%m%d-%H%M%S); mkdir -p "$BK"
[ -f "$KC" ] && cp -p "$KC" "$BK/"
for k in $KEXTS; do [ -d "$EXT/$k.kext" ] && ditto "$EXT/$k.kext" "$BK/$k.kext"; done
[ -d "$GB" ] && ditto "$GB" "$BK/GPUBundles"
echo "Yedek: $BK"
OLD=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}' || true)

echo "→ Metal plugin + Mesa ANV (/Library/GPUBundles)"
TMP=$(mktemp -d); tar -xJf "$HERE/binaries/GPUBundles.tar.xz" -C "$TMP"
rm -rf "$GB.new"; ditto "$TMP/GPUBundles" "$GB.new"; rm -rf "$TMP"
xattr -cr "$GB.new"; chown -R root:wheel "$GB.new"; chmod -R u=rwX,go=rX "$GB.new"
codesign -s - -f "$GB.new/NVMTLDriver.bundle" >/dev/null 2>&1 || true
printf '!WindowServer\n!Terminal\n!System Settings\n' > "$GB.new/nvmtl-allow.txt"
chmod 644 "$GB.new/nvmtl-allow.txt"
rm -rf "$GB"; mv "$GB.new" "$GB"

echo "→ Kextler (/Library/Extensions)"
for k in $KEXTS; do
  rm -rf "$EXT/$k.kext.new"; ditto --norsrc --noextattr "$HERE/binaries/Extensions/$k.kext" "$EXT/$k.kext.new"
  find "$EXT/$k.kext.new" -name '._*' -delete; chown -R root:wheel "$EXT/$k.kext.new"; chmod -R 755 "$EXT/$k.kext.new"
  rm -rf "$EXT/$k.kext"; mv "$EXT/$k.kext.new" "$EXT/$k.kext"
done

echo "→ AuxKC derleniyor (1-2 dk)"
NEW="$KC.offline-new"; rm -f "$NEW"
restore() { for k in $KEXTS; do rm -rf "$EXT/$k.kext"; [ -d "$BK/$k.kext" ] && ditto "$BK/$k.kext" "$EXT/$k.kext"; done; }
if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW" -z > "$BK/kmutil.log" 2>&1; then
  echo "HATA: AuxKC derlenemedi ($BK/kmutil.log). Kextler geri alindi."; restore; exit 1
fi
INS=$(kmutil inspect -a x86_64 -A "$NEW" 2>/dev/null); miss=0
for b in $OLD; do printf '%s\n' "$INS" | grep -q "^$b[[:space:]]" || { echo "EKSIK: $b"; miss=1; }; done
[ $miss = 0 ] || { echo "HATA: yeni koleksiyonda eksik kext. Geri alindi."; rm -f "$NEW"; restore; exit 1; }
mv -f "$NEW" "$KC"
printf '%s\n' "$INS" | grep watchthelight | cut -f1-2

echo "→ Yardimci scriptler ve acilista otomatik GPU"
mkdir -p /usr/local/bin
install -m 755 -o root -g wheel "$REPO/system/usr-local-bin/xegfx-aktif-et.sh" /usr/local/bin/xegfx-aktif-et.sh
install -m 755 -o root -g wheel "$REPO/system/usr-local-bin/xegfx-kaldir.sh" /usr/local/bin/xegfx-kaldir.sh
install -m 755 -o root -g wheel "$REPO/scripts/xegfx-autostart.sh" "$D/xegfx-autostart.sh"
install -m 644 -o root -g wheel "$REPO/system/LaunchDaemons/org.local.xegfx-autostart.plist" /Library/LaunchDaemons/org.local.xegfx-autostart.plist
rm -f "$D/autostart.disabled" "$D/autostart.inprogress"; touch "$D/autostart.ok"
echo
echo "Kuruldu. Yeniden baslatin. Giris ekraninda ~1 dk sonra ekran bir kez kararir (GPU devreye girer), sonra giris yapin."
echo "Geri almak icin: sudo bash $0 geri"
