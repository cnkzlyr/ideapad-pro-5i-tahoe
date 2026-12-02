#!/bin/bash
set -euo pipefail

# OpenCore'u USB'den (/Volumes/OPENCORE) dahili NVMe SSD'nin EFI bolumune tasir.
# Windows'un EFI/Microsoft klasorune DOKUNMAZ.
# Kullanim:
#   bash scripts/1-ssd-efi-kur.sh
#   bash scripts/1-ssd-efi-kur.sh --quiet-boot   (verbose -v yazilarini da kapatir)

QUIET_BOOT=0
if [ "${1:-}" = "--quiet-boot" ]; then
  QUIET_BOOT=1
fi

PB="/usr/libexec/PlistBuddy"

if [ ! -d "/Volumes/OPENCORE/EFI/OC" ]; then
  echo "HATA: /Volumes/OPENCORE/EFI/OC bulunamadi! Lutfen kurulum USB'sini takin."
  exit 1
fi

EFI_SLICE=$(diskutil list internal physical | awk '/ EFI /{print $NF; exit}')
if [ -z "${EFI_SLICE:-}" ]; then
  echo "HATA: Dahili diskte EFI bolumu bulunamadi!"
  diskutil list internal physical
  exit 1
fi

echo "✓ Dahili SSD EFI bolumu bulundu: $EFI_SLICE"
sudo diskutil mount "$EFI_SLICE"

MNT=$(diskutil info "$EFI_SLICE" | awk -F': *' '/Mount Point/{print $2}')
if [ -z "${MNT:-}" ] || [ ! -d "$MNT" ]; then
  echo "HATA: $EFI_SLICE baglanamadi!"
  exit 1
fi
echo "✓ Baglandi: $MNT"

if [ -d "$MNT/EFI/Microsoft" ]; then
  echo "✓ Windows EFI/Microsoft klasoru tespit edildi (DOKUNULMAYACAK)."
fi

sudo mkdir -p "$MNT/EFI/BOOT"
if [ -f "$MNT/EFI/BOOT/BOOTx64.efi" ] && [ ! -f "$MNT/EFI/BOOT/BOOTx64.efi.winbak" ]; then
  sudo cp -p "$MNT/EFI/BOOT/BOOTx64.efi" "$MNT/EFI/BOOT/BOOTx64.efi.winbak"
  echo "✓ Mevcut BOOTx64.efi -> BOOTx64.efi.winbak olarak yedeklendi."
fi

echo "→ OpenCore dosyalari SSD EFI'ye kopyalaniyor..."
sudo cp /Volumes/OPENCORE/EFI/BOOT/BOOTx64.efi "$MNT/EFI/BOOT/BOOTx64.efi"
sudo rm -rf "$MNT/EFI/OC"
sudo cp -R /Volumes/OPENCORE/EFI/OC "$MNT/EFI/"

CFG="$MNT/EFI/OC/config.plist"
echo "→ SSD config.plist optimize ediliyor..."
sudo "$PB" -c "Set :Misc:Debug:Target 0" "$CFG"
sudo "$PB" -c "Set :Misc:Debug:SysReport false" "$CFG"
sudo "$PB" -c "Set :Misc:Boot:Timeout 3" "$CFG"
sudo "$PB" -c "Set :Misc:Boot:LauncherOption Full" "$CFG"
sudo "$PB" -c "Set :Misc:Security:AllowSetDefault true" "$CFG"

if [ "$QUIET_BOOT" -eq 1 ]; then
  GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"
  CUR_ARGS=$("$PB" -c "Print :NVRAM:Add:$GUID:boot-args" "$CFG")
  NEW_ARGS=$(printf '%s' "$CUR_ARGS" | sed -E 's/(^| )-v( |$)/ /g; s/ +/ /g; s/^ //; s/ $//')
  sudo "$PB" -c "Set :NVRAM:Add:$GUID:boot-args $NEW_ARGS" "$CFG"
  echo "✓ Sessiz boot aktif edildi (-v kaldirildi): $NEW_ARGS"
fi

echo ""
echo "=========================================================="
echo "✓ BASARILI! SSD EFI icerigi:"
ls -la "$MNT/EFI"
echo "----------------------------------------------------------"
echo "Sonraki adim:"
echo "1) USB'yi cikarip bilgisayari yeniden baslatin."
echo "2) OpenCore menusunde 'Macintosh HD' uzerindeyken"
echo "   bir kez 'Ctrl + Enter' yapin (varsayilan disk olur)."
echo "3) Windows'a girmek icin acilista F12 -> Windows Boot Manager."
echo "=========================================================="
