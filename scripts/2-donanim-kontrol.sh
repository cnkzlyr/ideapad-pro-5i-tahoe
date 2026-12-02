#!/bin/bash

# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H) macOS Tahoe Donanim Kontrolu

echo "=== 1. SISTEM SURUMU & SIP ==="
sw_vers
csrutil status

echo ""
echo "=== 2. CPU TOPOLOJISI ==="
sysctl -n machdep.cpu.brand_string
sysctl machdep.cpu.core_count machdep.cpu.thread_count hw.physicalcpu hw.logicalcpu

echo ""
echo "=== 3. EKRAN / GPU ==="
system_profiler SPDisplaysDataType

echo ""
echo "=== 4. WI-FI (BE200) & BLUETOOTH ==="
ifconfig en0 2>/dev/null || true
system_profiler SPBluetoothDataType | head -n 30

echo ""
echo "=== 5. SES (AUDIO) ==="
system_profiler SPAudioDataType

echo ""
echo "=== 6. BATARYA ==="
pmset -g batt

echo ""
echo "=== 7. YUKLU 3. PARTI KEXTLER ==="
kextstat | grep -v "com.apple."

echo ""
echo "=== 8. BOOT ARGS ==="
nvram 7C436110-AB2A-4BBB-A880-FE41995C9F82:boot-args 2>/dev/null || true
