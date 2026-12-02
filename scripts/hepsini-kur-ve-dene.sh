#!/bin/bash
# ==============================================================================
# IdeaPad Pro 5i Tahoe — Tek Komutla Kurulum, Ses/Donanım Kontrolü ve Test
# Kullanım:
#   sudo bash scripts/hepsini-kur-ve-dene.sh kur    # Git pull + GPU/120Hz kur + 120hz-ac
#   sudo bash scripts/hepsini-kur-ve-dene.sh test   # Reboot sonrası profil + tam teşhis + ses/donanım özeti
# ==============================================================================
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "Başına sudo ekleyin: sudo bash $0 ${1:-kur}"; exit 1; }
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MODE="${1:-kur}"

case "$MODE" in
  kur)
    echo "=== [1/3] GPU + 120 Hz Performans Paketi (Yama 0014) Kuruluyor ==="
    bash "$REPO/scripts/xegfx-performans-kur.sh"
    echo ""
    echo "=== [2/3] Doğal 120 Hz Boot (-xe120hz) Açılıyor ==="
    bash "$REPO/scripts/xegfx-performans-kur.sh" 120hz-ac
    echo ""
    echo "=== [3/3] Donanım / Ses Durum Özeti ==="
    ioreg -rc IOPCIDevice -l 2>/dev/null | grep -iE '"model"|7728|7d51|272b' | head -n 12 || true
    echo ""
    echo "✓ Kurulum tamamlandı. Şimdi yeniden başlatın: sudo reboot"
    echo "  Açılınca tek komutla test edin: sudo bash scripts/hepsini-kur-ve-dene.sh test"
    ;;
  test)
    echo "=== [1/3] Canlı GPU / CPU / HW-Cursor Profili ==="
    bash "$REPO/scripts/xegfx-profil.sh"
    echo ""
    echo "=== [2/3] Tam GPU / 120 Hz Teşhis Raporu ==="
    bash "$REPO/scripts/xegfx-tam-teshis.sh"
    echo ""
    echo "=== [3/3] Ses (8086:7728) & Touchpad & Wi-Fi Özeti ==="
    echo "--- Ses Aygıtları ---"
    system_profiler SPAudioDataType 2>/dev/null | head -n 30 || true
    echo "--- SimpleHDA / AppleHDA Kextleri ---"
    kextstat 2>/dev/null | grep -iE "SimpleHDA|AppleHDA|VoodooI2C|itlwm" || true
    ;;
  *)
    echo "Kullanım: sudo bash $0 [kur|test]"
    exit 1
    ;;
esac
