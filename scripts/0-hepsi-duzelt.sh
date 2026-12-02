#!/bin/bash
set -euo pipefail

# Tek script: Sessiz & Hizli Boot + Tam Cozunurluk (2880x1800) + UI/Uyku Performans Ayarlari
# Dahili SSD EFI bolumundeki OpenCore yapilandirmasini gunceller (USB'deki EFI yedek olarak kalir).

PB="/usr/libexec/PlistBuddy"
GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"

echo "=== [1/4] Dahili SSD EFI bolumu baglaniyor ==="
EFI_SLICE=$(diskutil list internal physical | awk '/ EFI /{print $NF; exit}')
if [ -z "${EFI_SLICE:-}" ]; then
  echo "HATA: Dahili SSD'de EFI bolumu bulunamadi!"
  exit 1
fi

sudo diskutil mount "$EFI_SLICE" >/dev/null
MNT=$(diskutil info "$EFI_SLICE" | awk -F': *' '/Mount Point/{print $2}')
CFG="$MNT/EFI/OC/config.plist"

if [ ! -f "$CFG" ]; then
  echo "HATA: $CFG bulunamadi! Once scripts/1-ssd-efi-kur.sh calistirin."
  exit 1
fi

sudo cp -p "$CFG" "$CFG.oncesi-hizlandirma"
echo "✓ Yedek alindi: $CFG.oncesi-hizlandirma"

echo "=== [2/4] Sessiz & hizli acilis + tam cozunurluk (2880x1800) ayarlaniyor ==="
sudo "$PB" -c "Set :Misc:Debug:AppleDebug false" "$CFG"
sudo "$PB" -c "Set :Misc:Debug:ApplePanic false" "$CFG"
sudo "$PB" -c "Set :Misc:Debug:Target 0" "$CFG"
sudo "$PB" -c "Set :Misc:Debug:SysReport false" "$CFG"
sudo "$PB" -c "Set :Misc:Boot:Timeout 2" "$CFG"
sudo "$PB" -c "Set :Misc:Boot:LauncherOption Full" "$CFG"
sudo "$PB" -c "Set :Misc:Security:AllowSetDefault true" "$CFG"
sudo "$PB" -c "Set :UEFI:Output:Resolution Max" "$CFG"

i=0
while "$PB" -c "Print :Kernel:Add:$i:BundlePath" "$CFG" >/dev/null 2>&1; do
  bp=$("$PB" -c "Print :Kernel:Add:$i:BundlePath" "$CFG")
  if [ "$bp" = "DebugEnhancer.kext" ]; then
    sudo "$PB" -c "Set :Kernel:Add:$i:Enabled false" "$CFG"
    echo "✓ DebugEnhancer.kext kapatildi."
  fi
  i=$((i + 1))
done

CUR_ARGS=$("$PB" -c "Print :NVRAM:Add:$GUID:boot-args" "$CFG")
NEW_ARGS=$(printf '%s' "$CUR_ARGS" | sed -E 's/(^| )-v( |$)/ /g; s/(^| )debug=[^ ]+( |$)/ /g; s/(^| )-dbgenhdbg( |$)/ /g; s/ +/ /g; s/^ //; s/ $//')
case " $NEW_ARGS " in
  *" amfi=0x80 "*) ;;
  *) NEW_ARGS="$NEW_ARGS amfi=0x80" ;;
esac
case " $NEW_ARGS " in
  *" ipc_control_port_options=0 "*) ;;
  *) NEW_ARGS="$NEW_ARGS ipc_control_port_options=0" ;;
esac
sudo "$PB" -c "Set :NVRAM:Add:$GUID:boot-args $NEW_ARGS" "$CFG"
sudo rm -f "$MNT"/opencore-*.txt
echo "✓ Yeni boot-args: $NEW_ARGS"
echo "✓ Resolution: Max (2880x1800)"

echo "=== [3/4] S0ix uyku kilitlenme korumasi uygulaniyor ==="
sudo pmset -a sleep 0 disksleep 0 hibernatemode 0 standby 0 autopoweroff 0 displaysleep 15
echo "✓ pmset uyku korumasi aktif."

echo "=== [4/4] macOS arayuz tepki & animasyon optimizasyonlari uygulaniyor ==="
defaults write -g com.apple.SwiftUI.DisableSolarium -bool YES
defaults write com.apple.universalaccess reduceTransparency -bool YES
defaults write com.apple.universalaccess reduceMotion -bool YES
defaults write -g NSAutomaticWindowAnimationsEnabled -bool false
defaults write -g NSWindowResizeTime -float 0.001
defaults write -g QLPanelAnimationDuration -float 0
defaults write com.apple.dock expose-animation-duration -float 0.1
defaults write com.apple.dock springboard-show-duration -float 0
defaults write com.apple.dock springboard-hide-duration -float 0
defaults write com.apple.finder DisableAllAnimations -bool true
killall Dock Finder 2>/dev/null || true

echo ""
echo "====================================================================="
echo "✓ TAMAMLANDI! Simdi bilgisayari yeniden baslatin:"
echo "  - Acilistaki yazilar kaldirildi (Apple logosu ile hizli acilis)"
echo "  - Ekran tam cozunurluge (2880x1800) alindi"
echo "  - Pencere/Dock animasyonlari ve uyku donmalari optimize edildi"
echo ""
echo "NOT: Seffafliklar ve gercek Metal GPU hizlandirmasi (8086:7D51)"
echo "icin GPU surucusu (WTLIntelGfx / XeGfx) kaynak koddan derlenip"
echo "kurulmalidir (scripts/4-xegfx-hazirla.sh)."
echo "====================================================================="
