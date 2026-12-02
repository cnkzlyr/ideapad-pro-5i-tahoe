#!/bin/bash
set -euo pipefail

# macOS Tahoe - Lenovo IdeaPad Pro 5i Performans ve S0ix Uyku Korumasi

echo "[1/3] S0ix uyku kilitlenmesini onlemek icin uyku/hibernation kapatiliyor..."
sudo pmset -a sleep 0 disksleep 0 hibernatemode 0 standby 0 autopoweroff 0 displaysleep 15

echo "[2/3] Arayuz saydamligi ve Liquid Glass azaltiliyor (VESA/CPU yukunu dusurur)..."
defaults write -g com.apple.SwiftUI.DisableSolarium -bool YES
defaults write com.apple.universalaccess reduceTransparency -bool YES
defaults write com.apple.universalaccess reduceMotion -bool YES

echo "[3/3] Guncel pmset ayarlari:"
pmset -g

echo ""
echo "✓ Performans ve uyku korumasi uygulandi."
