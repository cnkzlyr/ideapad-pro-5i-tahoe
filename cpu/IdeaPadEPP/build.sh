#!/bin/bash
# IdeaPadEPP.kext derlemesi -> cpu/IdeaPadEPP/out/IdeaPadEPP.kext
set -euo pipefail
D=$(cd "$(dirname "$0")" && pwd)
SDK=${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}
K="$SDK/System/Library/Frameworks/Kernel.framework/Headers"
O="$D/out"; rm -rf "$O"; mkdir -p "$O/IdeaPadEPP.kext/Contents/MacOS"
F=(-arch x86_64 -mmacosx-version-min=15.0 -mkernel -ffreestanding -nostdinc -isysroot "$SDK" -I"$K"
   -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT -O2 -Wall -Werror -Wno-unused-parameter -fno-builtin -fno-common)
xcrun clang "${F[@]}" -c "$D/epp.c" -o "$O/epp.o"
xcrun clang "${F[@]}" -c "$D/kmod_info.c" -o "$O/kmod_info.o"
xcrun clang -arch x86_64 -mmacosx-version-min=15.0 -nostdlib -Xlinker -kext -lkmod -lcc_kext \
  "$O/epp.o" "$O/kmod_info.o" -o "$O/IdeaPadEPP.kext/Contents/MacOS/IdeaPadEPP"
cp "$D/Info.plist" "$O/IdeaPadEPP.kext/Contents/Info.plist"
codesign -s - -f "$O/IdeaPadEPP.kext" >/dev/null 2>&1 || true
echo "IdeaPadEPP.kext $(stat -f %z "$O/IdeaPadEPP.kext/Contents/MacOS/IdeaPadEPP") B -> $O/IdeaPadEPP.kext"
nm -u "$O/IdeaPadEPP.kext/Contents/MacOS/IdeaPadEPP"
