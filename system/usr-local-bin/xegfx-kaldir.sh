#!/bin/bash
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin"; exit 1; }
rm -rf /Library/Extensions/XeGfx*.kext /Library/Extensions/NMIntelFB.kext
rm -rf /Library/GPUBundles/NVMTLDriver.bundle /Library/GPUBundles/nvmtl /Library/GPUBundles/nvmtl-allow.txt
KB=/System/Library/KernelCollections/BootKernelExtensions.kc
KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository /Library/Extensions -A "$KC.clean" -z
mv -f "$KC.clean" "$KC"
kcditto >/dev/null 2>&1 || true
echo "✓ XeGfx tamamen kaldirildi. Yeniden baslatin."
