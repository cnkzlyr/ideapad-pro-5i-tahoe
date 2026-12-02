#!/bin/bash
set -euo pipefail

# WTLIntelGfx (XeGfx) Grafik Hizlandirma On Hazirlik Scripti
# Hedef: Intel Arc (8086:7D51, Arrow Lake-H Xe-LPG+) / macOS 26 Tahoe

echo "=== 1. ONKONTROLLER ==="
echo "- GPU Kontrol:"
ioreg -rc IOPCIDevice -l | grep -B 3 -A 5 "7d51" || echo "UYARI: 8086:7D51 gorunmedi, kontrol edin."

echo "- SIP Durumu:"
csrutil status

echo "- Boot Args (amfi=0x80 ve ipc_control_port_options=0 gereklidir):"
BARGS=$(nvram 7C436110-AB2A-4BBB-A880-FE41995C9F82:boot-args 2>/dev/null || true)
echo "$BARGS"

echo ""
echo "=== 2. XCODE COMMAND LINE TOOLS ==="
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Xcode Command Line Tools kurulu degil. Kurulum penceresi aciliyor..."
  xcode-select --install || true
  echo "Kurulum tamamlandiktan sonra bu scripti tekrar calistirin."
  exit 0
fi
echo "✓ Xcode CLT kurulu: $(xcode-select -p)"

echo ""
echo "=== 3. KAYNAK KODLARIN HAZIRLANMASI ==="
mkdir -p ~/src
if [ ! -d ~/src/WTLIntelGfx ]; then
  git clone https://github.com/watchthelight-labs/WTLIntelGfx.git ~/src/WTLIntelGfx
else
  echo "✓ ~/src/WTLIntelGfx zaten mevcut."
fi

if [ ! -d ~/src/kcabi ]; then
  git clone https://github.com/watchthelight-labs/WTLKcAbi.git ~/src/kcabi
else
  echo "✓ ~/src/kcabi zaten mevcut."
fi

echo ""
echo "================================================================="
echo "Sonraki adimlar icin ~/src/WTLIntelGfx/README.md ve"
echo "~/src/WTLIntelGfx/userland/BUILD.md dosyalarini takip edin:"
echo "  1) ~/src/xe-src (linux, freebsd, drm-kmod, linux-firmware)"
echo "  2) Rust + Meson + Ninja + LLVM (userland/BUILD.md)"
echo "  3) build/build_*.sh ve userland/scripts/build_*.sh"
echo "  4) sudo ~/src/WTLIntelGfx/tools/install.sh"
echo ""
echo "NOT: XeGfx kurmadan once SSD EFI + USB kurtarma diskinizin"
echo "calistigindan emin olun ve config.plist boot-args icine"
echo "'amfi=0x80 ipc_control_port_options=0' ekleyin."
echo "================================================================="
