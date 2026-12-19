#!/bin/bash
# ==============================================================================
# IdeaPad Pro 5i (285H / Arc 140T) — Tek Komutla Tam Performans + 120 Hz Kurulum
#
# Onceden derlenen Mesa ANV 0033 + WTLIntelGfx 0001-0017 + XeGfxIntelFB 0.10.1
# paketlerini kurar, acilista otomatik GPU LaunchDaemon'unu ayarlar,
# guvenli nvmtl-allow.txt yazar ve SSD EFI'de -xe120hz dogrular.
# Native INTC105E GPIO touchpad'e (-vi2c-force-polling eklemeden) dokunmaz.
#
# Kullanim: sudo bash ~/ideapad-pro-5i-tahoe/scripts/tam-performans-kur.sh
# ==============================================================================
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo bash $0"; exit 1; }

HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/.." && pwd)"

echo "======================================================================"
echo "  [1/5] Acilista otomatik GPU LaunchDaemon kuruluyor..."
echo "======================================================================"
bash "$HERE/xegfx-otomatik.sh"

echo ""
echo "======================================================================"
echo "  [2/5] Performans Paketi (Yamalar 0001-0017 + IntelFB 0.10.1 + Mesa 0033)"
echo "        ve AuxKC kuruluyor..."
echo "======================================================================"
bash "$HERE/xegfx-performans-kur.sh"

echo ""
echo "======================================================================"
echo "  [3/5] SSD EFI -xe120hz ve akici/120Hz bayraklari ayarlaniyor..."
echo "======================================================================"
bash "$HERE/xegfx-performans-kur.sh" 120hz-ac
mkdir -p /Library/XeGfx
touch /Library/XeGfx/akici /Library/XeGfx/hz120

echo ""
echo "======================================================================"
echo "  [4/5] Guvenli nvmtl-allow.txt yaziliyor (YouTube panic & [?] simge fix)..."
echo "======================================================================"
cat > /Library/GPUBundles/nvmtl-allow.txt <<'ALLOW'
!WindowServer
!Terminal
!Finder
!Dock
!System Settings
!iconservicesagent
!Spotlight
ALLOW
chmod 644 /Library/GPUBundles/nvmtl-allow.txt
cat /Library/GPUBundles/nvmtl-allow.txt

echo ""
echo "======================================================================"
echo "  [5/5] S0ix uyku kilitlenme korumasi (pmset) uygulaniyor..."
echo "======================================================================"
pmset -a sleep 0 displaysleep 15 standby 0 autopoweroff 0 powernap 0 hibernatemode 0 disksleep 0 tcpkeepalive 0 proximitywake 0 2>/dev/null || true

echo ""
echo "======================================================================"
echo "  ✓ TAM PERFORMANS + 120 Hz + OTOMATIK GPU KURULUMU TAMAMLANDI!"
echo "----------------------------------------------------------------------"
echo "  1) Simdi USB'yi cikarip yeniden baslatin:  sudo reboot"
echo "  2) OpenCore menusunde 'Macintosh HD' uzerindeyken bir kez 'Ctrl + Enter'"
echo "     yapin (varsayilan disk olur)."
echo "  3) Giris ekraninda ~1 dk bekleyin (GPU otomatik devreye girince ekran"
echo "     bir kez 2-3 sn kararir), sonra giris yapin."
echo "  4) Acilinca dogrulamak icin:"
echo "       sudo bash ~/ideapad-pro-5i-tahoe/scripts/xegfx-performans-kur.sh test"
echo "       bash ~/Downloads/IDEAPAD-120HZ-KIT/120HZ-DOGRULA.sh"
echo ""
echo "  (Sorun olursa tek komutla geri alma:"
echo "     sudo bash ~/ideapad-pro-5i-tahoe/scripts/xegfx-performans-kur.sh geri)"
echo "======================================================================"
