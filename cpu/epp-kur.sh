#!/bin/bash
# IdeaPadEPP: Arrow Lake CPU saat düzeltmesi (AuxKC) + açılış servisi + tek seferlik test.
#   sudo bash cpu/epp-kur.sh         -> derle, AuxKC'ye ekle, açılış servisini ve tek seferlik testi kur (sonra: sudo reboot)
#   sudo bash cpu/epp-kur.sh kapat   -> düzeltmeyi hemen kapat ve sonraki açılışlarda da uygulama (kext kalır)
#   sudo bash cpu/epp-kur.sh ac      -> kapat'ı geri al (sonraki açılışta uygulanır)
#   sudo bash cpu/epp-kur.sh adres   -> macOS güncellemesinden sonra çekirdek adreslerini yeniden hesapla
#   sudo bash cpu/epp-kur.sh tekrar  -> tek seferlik testi bir kez daha kur
#   sudo bash cpu/epp-kur.sh geri    -> IdeaPadEPP'den ÖNCEKİ AuxKC'yi geri yükle, her şeyi kaldır (sonra: sudo reboot)
# EPP değeri: /Library/XeGfx/epp.value (varsayılan 32; 0 en hızlı, 255 en tasarruflu)
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile çalıştırın: sudo bash $0 ${1:-}"; exit 1; }
HERE="$(cd "$(dirname "$0")" && pwd)"; REPO="$(cd "$HERE/.." && pwd)"
USER_NAME="${SUDO_USER:-can}"; U="/Users/$USER_NAME"
EXT=/Library/Extensions; D=/Library/XeGfx
KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KB=/System/Library/KernelCollections/BootKernelExtensions.kc
KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
ONCE_PL=/Library/LaunchDaemons/org.local.ideapad-epp-once.plist
BOOT_PL=/Library/LaunchDaemons/org.local.ideapad-epp.plist
mkdir -p "$D" "$U/xegfx-test-logs"

plist() {  # $1 dosya, $2 etiket, $3 betik, $4 LaunchOnlyOnce (true/false)
  cat > "$1" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$2</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>$3</string><string>$USER_NAME</string></array>
  <key>RunAtLoad</key><true/>
  <key>LaunchOnlyOnce</key><$4/>
</dict></plist>
EOF
  chown root:wheel "$1"; chmod 644 "$1"
}

adres() {  # çalışan çekirdeğin dosyasından statik adresler: bayrak, printf, bayrağı 1 yapan komut
  local K=/System/Library/Kernels/kernel
  local FU; FU=$(otool -l "$K" | awk '$1=="uuid"{print $2; exit}')
  [ "$FU" = "$(sysctl -n kern.uuid)" ] || { echo "HATA: $K çalışan çekirdekle aynı değil ($FU)"; return 1; }
  local L; L=$(/usr/bin/python3 -I - "$K" <<'PY'
import subprocess, re, sys
k = sys.argv[1]
syms = {}
for l in subprocess.run(['nm', k], capture_output=True, text=True).stdout.splitlines():
    p = l.split()
    if len(p) == 3 and p[2] in ('_xcpm_hwp_enabled', '_printf', '_xcpm_hwp_enable', '_xcpm_hwp_enable_end'):
        syms[p[2]] = int(p[0], 16)
flag, pf, fn = syms['_xcpm_hwp_enabled'], syms['_printf'], syms['_xcpm_hwp_enable']
out = subprocess.run(['otool', '-l', k], capture_output=True, text=True).stdout
data = open(k, 'rb').read()
for sn, sg, ad, sz, off in re.findall(r'sectname (\S+)\n\s+segname (\S+)\n\s+addr (0x[0-9a-f]+)\n\s+size (0x[0-9a-f]+)\n\s+offset (\d+)', out):
    ad, sz, off = int(ad, 16), int(sz, 16), int(off)
    if sn == '__text' and ad <= fn < ad + sz:
        for a in range(fn, min(fn + 0x400, ad + sz - 10)):
            b = data[off + a - ad: off + a - ad + 10]
            if b[:2] == b'\xc7\x05' and b[6:] == b'\x01\x00\x00\x00' and a + 10 + int.from_bytes(b[2:6], 'little', signed=True) == flag:
                print(f'0x{flag:x} 0x{pf:x} 0x{a:x}'); sys.exit(0)
sys.exit(1)
PY
) || { echo "HATA: _xcpm_hwp_enabled komutu bulunamadı"; return 1; }
  echo "$FU $L" > "$D/epp-kaddr.txt"; chmod 644 "$D/epp-kaddr.txt"
  echo "✓ çekirdek adresleri: $L"
}

kur_servis() {
  cp "$HERE/epp-boot.sh" "$D/epp-boot.sh"; cp "$HERE/epp-once.sh" "$D/epp-once.sh"
  cp "$REPO/scripts/cpu-frekans-teshis.sh" "$D/cpu-frekans-teshis.sh"
  chown root:wheel "$D"/epp-boot.sh "$D"/epp-once.sh "$D"/cpu-frekans-teshis.sh
  chmod 755 "$D"/epp-boot.sh "$D"/epp-once.sh "$D"/cpu-frekans-teshis.sh
  [ -f "$D/epp.value" ] || echo 32 > "$D/epp.value"
  rm -f "$D/epp.pending"
  plist "$BOOT_PL" org.local.ideapad-epp "$D/epp-boot.sh" false
  plist "$ONCE_PL" org.local.ideapad-epp-once "$D/epp-once.sh" true
  echo "✓ açılış servisi ($BOOT_PL) ve tek seferlik test ($ONCE_PL) kuruldu"
}

case "${1:-kur}" in
  geri)
    BK=$(ls -dtr "$D"/epp-backup-* 2>/dev/null | head -1 || true)      # en eski = IdeaPadEPP'den önceki
    [ -n "$BK" ] && [ -f "$BK/AuxiliaryKernelExtensions.kc" ] || { echo "HATA: yedek yok ($D/epp-backup-*)"; exit 1; }
    sysctl -w debug.ideapad_epp_hwp=0 2>/dev/null || true
    rm -f "$ONCE_PL" "$BOOT_PL" "$D"/epp-once.sh "$D"/epp-boot.sh "$D"/epp-kaddr.txt "$D"/epp.pending "$D"/epp.disabled
    rm -rf "$EXT/IdeaPadEPP.kext"
    cp -p "$BK/AuxiliaryKernelExtensions.kc" "$KC"
    echo "✓ AuxKC $BK yedeğinden geri yüklendi, IdeaPadEPP ve servisleri kaldırıldı. Şimdi: sudo reboot"
    exit 0 ;;
  kapat) touch "$D/epp.disabled"; sysctl -w debug.ideapad_epp_hwp=0 2>/dev/null || true; echo "✓ kapatıldı"; exit 0 ;;
  ac)    rm -f "$D/epp.disabled" "$D/epp.pending"; echo "✓ sonraki açılışta uygulanacak"; exit 0 ;;
  adres) adres; exit 0 ;;
  tekrar) plist "$ONCE_PL" org.local.ideapad-epp-once "$D/epp-once.sh" true; echo "✓ test bir sonraki açılışta"; exit 0 ;;
esac

echo "=== [1/5] Derleniyor ==="
su -l "$USER_NAME" -c "bash '$HERE/IdeaPadEPP/build.sh'" | grep 'IdeaPadEPP.kext'
NEW="$HERE/IdeaPadEPP/out/IdeaPadEPP.kext"; [ -d "$NEW" ] || { echo "HATA: derleme yok"; exit 1; }

echo "=== [2/5] Çekirdek adresleri ==="
adres

echo "=== [3/5] AuxKC yedekleniyor ==="
BK="$D/epp-backup-$(date +%Y%m%d-%H%M%S)"; mkdir -p "$BK"
cp -p "$KC" "$BK/AuxiliaryKernelExtensions.kc"
[ -d "$EXT/IdeaPadEPP.kext" ] && ditto "$EXT/IdeaPadEPP.kext" "$BK/IdeaPadEPP.kext"
OLD_KEXTS=$(kmutil inspect -a x86_64 -A "$KC" 2>/dev/null | awk -F'\t' '$1 ~ /^[a-z]+\.[A-Za-z0-9.-]+$/ && $1 !~ /^com\.apple\./ {print $1}')
echo "  yedek: $BK  (mevcut kextler: $(echo $OLD_KEXTS | wc -w | tr -d ' '))"
geri_kext() { rm -rf "$EXT/IdeaPadEPP.kext"; [ -d "$BK/IdeaPadEPP.kext" ] && ditto "$BK/IdeaPadEPP.kext" "$EXT/IdeaPadEPP.kext"; return 0; }

echo "=== [4/5] IdeaPadEPP.kext -> /Library/Extensions, yeni AuxKC ==="
rm -rf "$EXT/IdeaPadEPP.kext"; ditto "$NEW" "$EXT/IdeaPadEPP.kext"
find "$EXT/IdeaPadEPP.kext" -name '._*' -delete
chown -R root:wheel "$EXT/IdeaPadEPP.kext"; chmod -R 755 "$EXT/IdeaPadEPP.kext"
NEW_KC="$KC.epp-new"; rm -f "$NEW_KC"
if ! kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$NEW_KC" -z > "$BK/kmutil.log" 2>&1; then
  echo "HATA: AuxKC derlenemedi ($BK/kmutil.log). Hiçbir şey değişmedi."; tail -15 "$BK/kmutil.log"; geri_kext; exit 1
fi
INS=$(kmutil inspect -a x86_64 -A "$NEW_KC" 2>/dev/null); miss=0
for b in $OLD_KEXTS org.local.IdeaPadEPP; do
  grep -q "^$b[[:space:]]" <<< "$INS" || { echo "  EKSİK: $b"; miss=1; }
done
grep -q "^org.local.IdeaPadEPP[[:space:]]*1.1.0" <<< "$INS" || { echo "  IdeaPadEPP 1.1.0 değil"; miss=1; }
if [ "$miss" != 0 ]; then
  echo "HATA: yeni AuxKC'de eksik kext var. Hiçbir şey değişmedi."; rm -f "$NEW_KC"; geri_kext; exit 1
fi
mv -f "$NEW_KC" "$KC"
echo "✓ AuxKC güncellendi; eski kextlerin hepsi + IdeaPadEPP 1.1.0 doğrulandı."

echo "=== [5/5] Servisler ==="
kur_servis
echo; echo "Şimdi: sudo reboot"
echo "Kapatmak: sudo bash $0 kapat   |   Tamamen geri almak: sudo bash $0 geri && sudo reboot"
