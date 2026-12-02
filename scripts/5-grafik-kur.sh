#!/bin/bash
set -euo pipefail

# ==============================================================================
# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / iGPU 8086:7D51) - macOS 26 Tahoe
# Intel Arc Grafik Hizlandirma (WTLIntelGfx / XeGfx) Akilli Kontrol & Kurulum
#
# Ozellikler:
#   - Mevcut durumu kontrol eder (neyin hazir, neyin eksik oldugunu gosterir)
#   - Kaldigi yerden devam eder (Xcode CLT kurulumu sonrasi tekrar calistirilabilir)
#   - Hazir XeGfx 0.0.48 + XeGfxIntelFB 0.10 (0x7d518086 yamali) + Tahoe 26
#     icin XeGfxAccel, XeGfxAGDC, NVMTLDriver, libnvmtl_translate, Mesa ANV kurar
#   - Tek komutta kaldirma araci (/usr/local/bin/xegfx-kaldir.sh) olusturur
# ==============================================================================

[ "$(id -u)" != 0 ] || { echo "Normal kullanici olarak calistirin (sudo ile degil; script gerektiginde kendi ister)."; exit 1; }
[ "$(uname -m)" = "x86_64" ] || { echo "Bu script sadece x86_64 macOS icindir."; exit 1; }

SRC="$HOME/src"
WTL="$SRC/WTLIntelGfx"
X="$SRC/xe-userland"
DEPS="$SRC/deps"
OUTROOT="$SRC/XeGfx-build"
KCABI="$SRC/kcabi"
MP="/opt/local"
LLVM_CONFIG="$MP/libexec/llvm-20/bin/llvm-config"
SPIRVLLVM="$HOME/.local/nvgfx-llvm"
JOBS=$(sysctl -n hw.ncpu 2>/dev/null || echo 8)
[ "$JOBS" -gt 8 ] && JOBS=8

WTL_TAG="v0.0.48"
XIFB_TAG="xeintelfb-0.10"
DRM_REV="b97cbde15c5c3abfe44d78e8f57139e50f612fec"
MESA_REV="bffd91947efc1932da99aca69fc540d6d4201b0c"
VK_TAG="v1.4.328"
OGKM_TAG="615.78.08"
SPIRVLLVM_TAG="v20.1.19"
MACPORTS_URL="https://github.com/macports/macports-base/releases/download/v2.12.7/MacPorts-2.12.7-26-Tahoe.pkg"

export MAKEFLAGS="-j$JOBS" CMAKE_BUILD_PARALLEL_LEVEL="$JOBS" CARGO_BUILD_JOBS="$JOBS"
export PATH="$HOME/.venvs/mesa/bin:$HOME/.cargo/bin:$MP/bin:$MP/sbin:/usr/bin:/bin:/usr/sbin:/sbin"
export CC="/usr/bin/clang" CXX="/usr/bin/clang++" OBJC="/usr/bin/clang"

PB="/usr/libexec/PlistBuddy"
GUID="7C436110-AB2A-4BBB-A880-FE41995C9F82"

status_line() {
  local ok=$1 label=$2
  if [ "$ok" -eq 1 ]; then printf "  [✓] %s\n" "$label"; else printf "  [ ] %s\n" "$label"; fi
}

echo "====================================================================="
echo "  Intel Arc (8086:7D51) Grafik Hizlandirma — Durum Denetimi"
echo "====================================================================="

HAS_GPU=0; ioreg -rc IOPCIDevice -l | grep -qi "7d51" && HAS_GPU=1 || true
HAS_CLT=0; xcode-select -p >/dev/null 2>&1 && HAS_CLT=1 || true
HAS_MP=0; [ -x "$MP/bin/port" ] && HAS_MP=1 || true
HAS_LLVM=0; [ -x "$LLVM_CONFIG" ] && [ -f "$MP/libexec/llvm-20/lib/libLLVM.dylib" ] && HAS_LLVM=1 || true
HAS_SPIRV=0; [ -f "$SPIRVLLVM/lib/pkgconfig/LLVMSPIRVLib.pc" ] && HAS_SPIRV=1 || true
HAS_RUST=0; [ -x "$HOME/.cargo/bin/cargo" ] && HAS_RUST=1 || true
HAS_ANV=0; [ -f "$X/prefix/lib/libvulkan_intel.dylib" ] && [ -f "$X/prefix/lib/libdrm.2.dylib" ] && HAS_ANV=1 || true
HAS_PLUG=0; [ -x "$OUTROOT/plugin/NVMTLDriver.bundle/Contents/MacOS/NVMTLDriver" ] && [ -f "$OUTROOT/xlate/libnvmtl_translate.dylib" ] && HAS_PLUG=1 || true
HAS_KEXTS=0
if [ -d "$OUTROOT/kexts/XeGfxAccel/26/XeGfxAccel.kext" ] && [ -d "$OUTROOT/kexts/XeGfxAGDC/XeGfxAGDC.kext" ] && [ -d "$WTL/out/XeGfx.kext" ] \
   && strings "$OUTROOT/kexts/XeGfxAGDC/XeGfxAGDC.kext/Contents/MacOS/XeGfxAGDC" 2>/dev/null | grep 'XeGfxIntelFramebuffer' >/dev/null 2>&1; then
  HAS_KEXTS=1
fi
HAS_INST=0
if [ -d "/Library/Extensions/XeGfx.kext" ] && [ -d "/Library/Extensions/XeGfxAccel.kext" ] \
   && [ -d "/Library/Extensions/XeGfxAGDC.kext" ] && [ -d "/Library/Extensions/XeGfxIntelFB.kext" ] \
   && [ -d "/Library/GPUBundles/NVMTLDriver.bundle" ] && [ -f "/Library/GPUBundles/nvmtl/libvulkan_intel.dylib" ] \
   && strings "/Library/Extensions/XeGfxIntelFB.kext/Contents/MacOS/XeGfxIntelFB" 2>/dev/null | grep 'boot vram: console' >/dev/null 2>&1 \
   && strings "/Library/Extensions/XeGfxAGDC.kext/Contents/MacOS/XeGfxAGDC" 2>/dev/null | grep 'XeGfxIntelFramebuffer' >/dev/null 2>&1; then
  HAS_INST=1
fi
HAS_ACT=0; [ -x "/usr/local/bin/xegfx-aktif-et.sh" ] && [ -x "/usr/local/bin/xegfx-kaldir.sh" ] && HAS_ACT=1 || true

status_line "$HAS_GPU"   "Intel Arc iGPU (8086:7D51)"
status_line "$HAS_CLT"   "Xcode Command Line Tools"
status_line "$HAS_MP"    "MacPorts (Tahoe 26)"
status_line "$HAS_LLVM"  "MacPorts LLVM 20 + Clang 20"
status_line "$HAS_SPIRV" "SPIRV-LLVM-Translator (20.1.19)"
status_line "$HAS_RUST"  "Rust (cargo)"
status_line "$HAS_ANV"   "Mesa ANV + libdrm"
status_line "$HAS_PLUG"  "NVMTLDriver.bundle + libnvmtl_translate.dylib"
status_line "$HAS_KEXTS" "XeGfx 0.0.48 + XeGfxAccel (26) + XeGfxAGDC"
status_line "$HAS_INST"  "Sisteme kurulum (/Library/Extensions & AuxKC)"
status_line "$HAS_ACT"   "Aktiflestirme scripti (/usr/local/bin/xegfx-aktif-et.sh)"
echo "====================================================================="
echo ""

if [ "$HAS_CLT" -eq 0 ]; then
  echo "→ Adim 1: Xcode Command Line Tools kurulu degil."
  echo "  Ekrana acilacak pencerede 'Yukle / Install' butonuna basin."
  xcode-select --install || true
  echo ""
  echo "Kurulum bittikten sonra ayni komutu tekrar calistirin:"
  echo "  bash $0"
  exit 0
fi

SDKROOT=$(xcrun --sdk macosx --show-sdk-path)
export SDKROOT
echo "✓ Kullanilan macOS SDK: $SDKROOT"

echo ""
echo "Sudo yetkisi istenecek (MacPorts, sistem kext kurulumu ve SSD EFI icin):"
sudo -v
( while kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null; sleep 50; done ) &
KEEPALIVE=$!
trap 'kill $KEEPALIVE 2>/dev/null || true' EXIT

# --- 1. SSD EFI Ayarlari (amfi, ipc, xegfx.nvram_trace, GFX0 display property) ---
echo "=== [1/7] SSD EFI & boot-args kontrol ediliyor ==="
EFI_SLICE=$(diskutil list internal physical | awk '/ EFI /{print $NF; exit}')
if [ -n "${EFI_SLICE:-}" ]; then
  sudo diskutil mount "$EFI_SLICE" >/dev/null || true
  MNT=$(diskutil info "$EFI_SLICE" | awk -F': *' '/Mount Point/{print $2}')
  CFG="$MNT/EFI/OC/config.plist"
  if [ -f "$CFG" ]; then
    sudo cp -p "$CFG" "$CFG.oncesi-xegfx"
    CUR_ARGS=$("$PB" -c "Print :NVRAM:Add:$GUID:boot-args" "$CFG" 2>/dev/null || echo "")
    NEW_ARGS="$CUR_ARGS"
    for flag in "amfi=0x80" "ipc_control_port_options=0" "xegfx.nvram_trace=0"; do
      case " $NEW_ARGS " in
        *" $flag "*) ;;
        *) NEW_ARGS="$NEW_ARGS $flag" ;;
      esac
    done
    NEW_ARGS=$(printf '%s' "$NEW_ARGS" | sed -E 's/ +/ /g; s/^ //; s/ $//')
    sudo "$PB" -c "Set :NVRAM:Add:$GUID:boot-args $NEW_ARGS" "$CFG"
    # GFX0 property for XeGfxIntelFB (UEFIGraphicsFB must remain Enabled on this machine to boot!)
    "$PB" -c "Print :DeviceProperties:Add:PciRoot(0x0)/Pci(0x2,0x0)" "$CFG" >/dev/null 2>&1 || \
      sudo "$PB" -c "Add :DeviceProperties:Add:PciRoot(0x0)/Pci(0x2,0x0) dict" "$CFG"
    "$PB" -c "Print :DeviceProperties:Add:PciRoot(0x0)/Pci(0x2,0x0):name" "$CFG" >/dev/null 2>&1 || \
      sudo "$PB" -c "Add :DeviceProperties:Add:PciRoot(0x0)/Pci(0x2,0x0):name string display" "$CFG"
    "$PB" -c "Print :DeviceProperties:Add:PciRoot(0x0)/Pci(0x2,0x0):AAPL,boot-display" "$CFG" >/dev/null 2>&1 || \
      sudo "$PB" -c "Add :DeviceProperties:Add:PciRoot(0x0)/Pci(0x2,0x0):AAPL,boot-display data" "$CFG"
    sudo python3 - <<PY "$CFG" 2>/dev/null || true
import plistlib, sys
p = sys.argv[1]
with open(p, 'rb') as f: c = plistlib.load(f)
d = c.setdefault('DeviceProperties', {}).setdefault('Add', {}).setdefault('PciRoot(0x0)/Pci(0x2,0x0)', {})
d['AAPL,boot-display'] = b'\x01\x00\x00\x00'
d['name'] = 'display'
d['model'] = 'Intel Arrow Lake Xe-LPG+'
for e in c.get('Kernel', {}).get('Add', []):
    if e.get('BundlePath') == 'UEFIGraphicsFB.kext' and not e.get('Enabled'):
        e['Enabled'] = True
        print('✓ UEFIGraphicsFB.kext yeniden acildi (acilis guvenligi icin gerekli).')
with open(p, 'wb') as f: plistlib.dump(c, f)
PY
    echo "✓ SSD EFI guncellendi (boot-args + GFX0 display ozelligi)."
  fi
fi

# --- 2. MacPorts & Binary Araclar ---
echo "=== [2/7] MacPorts & Araclar kontrol ediliyor ==="
if [ "$HAS_MP" -eq 0 ]; then
  PKG="/tmp/MacPorts-26-Tahoe.pkg"
  echo "→ MacPorts Tahoe paketi indiriliyor..."
  curl -fL --retry 3 -o "$PKG" "$MACPORTS_URL"
  sudo installer -pkg "$PKG" -target /
  rm -f "$PKG"
fi
if [ "$HAS_LLVM" -eq 0 ]; then
  echo "→ MacPorts ile llvm-20, meson, ninja, glslang, cmake kuruluyor..."
  sudo "$MP/bin/port" -N selfupdate
  sudo "$MP/bin/port" -N -b install llvm-20 clang-20
  sudo "$MP/bin/port" -N install meson ninja glslang cmake pkgconfig bison flex python314
fi

if [ "$HAS_ANV" -eq 0 ]; then
  if [ ! -x "$HOME/.venvs/mesa/bin/python3" ]; then
    "$MP/bin/python3.14" -m venv "$HOME/.venvs/mesa"
  fi
  "$HOME/.venvs/mesa/bin/pip" install --quiet --upgrade pip mako pyyaml packaging
fi

if [ "$HAS_SPIRV" -eq 0 ]; then
  echo "→ SPIRV-LLVM-Translator derleniyor (5-15 dk surebilir)..."
  mkdir -p "$SRC"
  S_DIR="$SRC/SPIRV-LLVM-Translator"
  [ -d "$S_DIR/.git" ] || { git init -q "$S_DIR"; git -C "$S_DIR" remote add origin https://github.com/KhronosGroup/SPIRV-LLVM-Translator.git; }
  git -C "$S_DIR" fetch -q --depth 1 origin "refs/tags/$SPIRVLLVM_TAG"
  git -C "$S_DIR" checkout -q --force FETCH_HEAD
  rm -rf "$S_DIR/build"
  cmake -S "$S_DIR" -B "$S_DIR/build" -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$SPIRVLLVM" \
    -DLLVM_DIR="$("$LLVM_CONFIG" --cmakedir)" -DLLVM_INCLUDE_TESTS=OFF -DCMAKE_OSX_SYSROOT="$SDKROOT" \
    -DCMAKE_IGNORE_PREFIX_PATH=/usr/local
  ninja -C "$S_DIR/build" -j"$JOBS"
  cmake --install "$S_DIR/build"
fi

if [ "$HAS_RUST" -eq 0 ]; then
  echo "→ Rust (rustup) kuruluyor..."
  curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --profile minimal --default-toolchain stable
fi

# --- 3. Kaynak Kodlar & Hazir Kext Zip'leri ---
echo "=== [3/7] Kaynak kodlar ve hazir XeGfx kextleri indiriliyor ==="
mkdir -p "$SRC" "$X" "$DEPS" "$OUTROOT/kexts" "$OUTROOT/plugin" "$OUTROOT/xlate"

fetch_git() {
  local d=$1 url=$2 rev=$3
  if [ ! -d "$d/.git" ]; then
    git init -q "$d"
    git -C "$d" remote add origin "$url"
  fi
  if [ "$(git -C "$d" rev-parse HEAD 2>/dev/null || true)" != "$rev" ]; then
    git -C "$d" fetch -q --depth 1 origin "$rev"
    git -C "$d" checkout -q --force FETCH_HEAD
  fi
}

fetch_git "$WTL" "https://github.com/watchthelight-labs/WTLIntelGfx.git" "$WTL_TAG"
fetch_git "$KCABI" "https://github.com/watchthelight-labs/WTLKcAbi.git" "main"
fetch_git "$X/drm" "https://gitlab.freedesktop.org/mesa/libdrm.git" "$DRM_REV"
fetch_git "$X/mesa" "https://gitlab.freedesktop.org/mesa/mesa.git" "$MESA_REV"
fetch_git "$X/Vulkan-Headers" "https://github.com/KhronosGroup/Vulkan-Headers.git" "refs/tags/$VK_TAG"
ln -sfn "$X/Vulkan-Headers" "$DEPS/Vulkan-Headers"

OGKM="$DEPS/open-gpu-$OGKM_TAG"
if [ ! -d "$OGKM/src/nvidia/generated" ]; then
  curl -fL --retry 3 -o "/tmp/ogkm.tar.gz" "https://github.com/NVIDIA/open-gpu-kernel-modules/archive/refs/tags/$OGKM_TAG.tar.gz"
  rm -rf "$DEPS/open-gpu-kernel-modules-$OGKM_TAG" "$OGKM"
  tar -xzf "/tmp/ogkm.tar.gz" -C "$DEPS"
  mv "$DEPS/open-gpu-kernel-modules-$OGKM_TAG" "$OGKM"
  rm -f "/tmp/ogkm.tar.gz"
fi

# Prebuilt XeGfx 0.0.48
if [ ! -d "$WTL/out/XeGfx.kext" ]; then
  mkdir -p "$WTL/out"
  curl -fL --retry 3 -o "/tmp/XeGfx-$WTL_TAG.zip" "https://github.com/watchthelight-labs/WTLIntelGfx/releases/download/$WTL_TAG/XeGfx-0.0.48.zip"
  ditto -x -k "/tmp/XeGfx-$WTL_TAG.zip" "$WTL/out"
  rm -f "/tmp/XeGfx-$WTL_TAG.zip"
fi

# Build XeGfxIntelFB 0.9.7 with samwu07 bootvram+backlight+VBL patch for 8086:7D51
XIFB_STAGE="$SRC/XeGfxIntelFB-bootvram"
XIFB_BUILD="$OUTROOT/kexts/XeGfxIntelFB-bootvram"
XIFB_KEXT="$XIFB_BUILD/XeGfxIntelFB/XeGfxIntelFB.kext"
if [ ! -d "$XIFB_KEXT" ] || ! strings "$XIFB_KEXT/Contents/MacOS/XeGfxIntelFB" 2>/dev/null | grep 'boot vram: console' >/dev/null 2>&1; then
  echo "→ XeGfxIntelFB (0.9.7 + bootvram + VBL + parlaklik yamasi) derleniyor..."
  rm -rf "$XIFB_STAGE" "$XIFB_BUILD"
  mkdir -p "$XIFB_STAGE/kexts" "$XIFB_STAGE/build"
  ditto --norsrc --noextattr "$WTL/kexts/XeGfxIntelFB" "$XIFB_STAGE/kexts/XeGfxIntelFB"
  cp "$WTL/build/build_xegfxintelfb.sh" "$XIFB_STAGE/build/build_xegfxintelfb.sh"
  sed -i '' 's/-Werror //g' "$XIFB_STAGE/build/build_xegfxintelfb.sh" 2>/dev/null || true
  curl -fL --retry 3 -o "/tmp/bootvram.patch" \
    "https://raw.githubusercontent.com/samwu07/xegfx-thinkbook14plus-mtl/main/metal-stack/xeintelfb/bootvram.patch"
  (cd "$XIFB_STAGE" && patch -p1 -N < "/tmp/bootvram.patch")
  rm -f "/tmp/bootvram.patch"
  OUTROOT="$XIFB_BUILD" bash "$XIFB_STAGE/build/build_xegfxintelfb.sh"
  plutil -replace CFBundleVersion -string 0.9.7 "$XIFB_KEXT/Contents/Info.plist"
  plutil -replace CFBundleShortVersionString -string 0.9.7 "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Set :IOKitPersonalities:XeGfxIntelFramebuffer:IOPCIMatch 0x7d518086 0x7d678086" "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Delete :IOKitPersonalities:XeGfxBacklight" "$XIFB_KEXT/Contents/Info.plist" >/dev/null 2>&1 || true
  "$PB" -c "Add :IOKitPersonalities:XeGfxBacklight dict" "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Add :IOKitPersonalities:XeGfxBacklight:CFBundleIdentifier string org.watchthelight.XeGfxIntelFB" "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Add :IOKitPersonalities:XeGfxBacklight:IOClass string XeGfxBacklight" "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Add :IOKitPersonalities:XeGfxBacklight:IOProviderClass string IOACPIPlatformDevice" "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Add :IOKitPersonalities:XeGfxBacklight:IONameMatch string APP0002" "$XIFB_KEXT/Contents/Info.plist"
  "$PB" -c "Add :IOKitPersonalities:XeGfxBacklight:IOProbeScore integer 1000" "$XIFB_KEXT/Contents/Info.plist"
  find "$XIFB_KEXT" -name '._*' -delete
  codesign -s - -f "$XIFB_KEXT" >/dev/null 2>&1 || true
fi

# --- 4. Userland (libdrm + Mesa ANV) ---
echo "=== [4/7] libdrm ve Mesa ANV kontrol/derleme ==="
if [ "$HAS_ANV" -eq 0 ]; then
  P_DIR="$WTL/userland/patches"
  for d_patch in "$X/drm:libdrm-macos.patch,libdrm-xegfx.patch" "$X/mesa:mesa-macos.patch,mesa-xegfx.patch"; do
    d="${d_patch%%:*}"; plist="${d_patch#*:}"
    git -C "$d" reset -q --hard HEAD
    git -C "$d" clean -qfdx
    IFS=',' read -ra arr <<< "$plist"
    for p in "${arr[@]}"; do
      git -C "$d" apply "$P_DIR/$p"
    done
  done

  mkdir -p "$X/sdk-pc"
  printf 'Name: expat\nDescription: expat from SDK\nVersion: 2.7.1\nLibs: -lexpat\nCflags:\n' > "$X/sdk-pc/expat.pc"

  echo "→ libdrm derleniyor..."
  export MACOSX_DEPLOYMENT_TARGET=11.0 PKG_CONFIG_LIBDIR="$X/prefix/lib/pkgconfig"
  rm -rf "$X/drm/build"
  meson setup "$X/drm/build" "$X/drm" --prefix="$X/prefix" --libdir=lib -Dbuildtype=release \
    -Dc_args=-mmacosx-version-min=11.0 -Dc_link_args=-mmacosx-version-min=11.0 \
    -Dintel=disabled -Damdgpu=disabled -Dradeon=disabled -Dnouveau=disabled -Dvmwgfx=disabled -Domap=disabled \
    -Dexynos=disabled -Dtegra=disabled -Dvc4=disabled -Detnaviv=disabled \
    -Dcairo-tests=disabled -Dman-pages=disabled -Dvalgrind=disabled -Dtests=false -Dinstall-test-programs=false
  ninja -C "$X/drm/build" -j"$JOBS"
  meson install -C "$X/drm/build"

  echo "→ mesa_clc + vtn_bindgen2 derleniyor..."
  LLVM_LIB=$("$LLVM_CONFIG" --libdir)
  unset MACOSX_DEPLOYMENT_TARGET PKG_CONFIG_LIBDIR
  export PKG_CONFIG_PATH="$SPIRVLLVM/lib/pkgconfig"
  printf "[binaries]\nllvm-config = '%s'\ncmake = 'false'\n" "$LLVM_CONFIG" > "$X/native-llvm.ini"
  rm -rf "$X/mesa/build-host"
  meson setup "$X/mesa/build-host" "$X/mesa" --native-file "$X/native-llvm.ini" --prefix="$X/host" -Dbuildtype=release \
    -Dmesa-clc=enabled -Dinstall-mesa-clc=true -Dllvm=enabled -Dshared-llvm=enabled \
    -Dc_link_args="-Wl,-rpath,$LLVM_LIB" -Dcpp_link_args="-Wl,-rpath,$LLVM_LIB" \
    -Dvulkan-drivers= -Dgallium-drivers= -Dplatforms= -Dopengl=false -Dgles1=disabled -Dgles2=disabled \
    -Degl=disabled -Dglx=disabled -Dglvnd=disabled -Dvulkan-layers= -Dtools= \
    -Dbuild-tests=false -Dexpat=disabled -Dzstd=disabled -Dlibunwind=disabled -Dlmsensors=disabled \
    -Dvalgrind=disabled -Dxlib-lease=disabled -Dgallium-rusticl=false
  ninja -C "$X/mesa/build-host" -j"$JOBS"
  meson install -C "$X/mesa/build-host"

  echo "→ Mesa ANV (libvulkan_intel.dylib) derleniyor..."
  export MACOSX_DEPLOYMENT_TARGET=14.4 PATH="$X/host/bin:$PATH" PKG_CONFIG_LIBDIR="$X/prefix/lib/pkgconfig:$X/sdk-pc"
  unset PKG_CONFIG_PATH
  printf "[binaries]\ncmake = 'false'\nllvm-config = 'false'\n" > "$X/native-target.ini"
  rm -rf "$X/mesa/build"
  meson setup "$X/mesa/build" "$X/mesa" --native-file "$X/native-target.ini" --prefix="$X/prefix" --libdir=lib \
    -Dbuildtype=release -Db_ndebug=true \
    -Dc_args=-mmacosx-version-min=14.4 -Dcpp_args=-mmacosx-version-min=14.4 -Dobjc_args=-mmacosx-version-min=14.4 \
    -Dc_link_args=-mmacosx-version-min=14.4 -Dcpp_link_args=-mmacosx-version-min=14.4 \
    -Dvulkan-drivers=intel -Dgallium-drivers= -Dplatforms= -Dtools=drm-shim -Dllvm=disabled \
    -Dmesa-clc=system -Dprecomp-compiler=auto \
    -Dopengl=false -Dgles1=disabled -Dgles2=disabled -Degl=disabled -Dglx=disabled -Dglvnd=disabled -Dgbm=disabled \
    -Dvulkan-layers= -Dbuild-tests=false -Dexpat=enabled -Dzstd=disabled -Dlibunwind=disabled -Dlmsensors=disabled \
    -Dvalgrind=disabled -Dxlib-lease=disabled -Dgallium-rusticl=false -Dvideo-codecs=
  ninja -C "$X/mesa/build" -j"$JOBS"
  meson install -C "$X/mesa/build"
fi

# --- 5. Metal Plugin + Translator ---
echo "=== [5/7] Metal Plugin + Shader Translator kontrol/derleme ==="
if [ "$HAS_PLUG" -eq 0 ]; then
  RELEASE=1 XEGFX_DEPS="$DEPS" XEGFX_OUT="$OUTROOT" bash "$WTL/build/build_plugin.sh"
  NVGFX_REF_PKGROOT="$OUTROOT/xlate" XEGFX_OUT="$OUTROOT" bash "$WTL/build/build_xlate.sh"
  B="$OUTROOT/plugin/NVMTLDriver.bundle"
  rm -rf "$B"; mkdir -p "$B/Contents/MacOS"
  cp "$OUTROOT/plugin/NVMTLDriver" "$B/Contents/MacOS/NVMTLDriver"
  cat > "$B/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleExecutable</key><string>NVMTLDriver</string>
	<key>CFBundleIdentifier</key><string>com.nullmoth.NVMTLDriver</string>
	<key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
	<key>CFBundleName</key><string>NVMTLDriver</string>
	<key>CFBundlePackageType</key><string>BNDL</string>
	<key>CFBundleShortVersionString</key><string>0.1</string>
	<key>CFBundleVersion</key><string>0.1</string>
</dict>
</plist>
PLIST
  codesign -s - -f "$B" >/dev/null 2>&1 || true
fi

# --- 6. Kernel Kexts (Tahoe 26) ---
echo "=== [6/7] XeGfxAccel (26) ve XeGfxAGDC kontrol/derleme ==="
if [ "$HAS_KEXTS" -eq 0 ] || [ "${1:-}" = "--force" ]; then
  # Target XeGfxIntelFramebuffer specifically so UEFIGraphicsFB (.Display_boot) never misleads AGDC
  python3 - <<PY "$WTL/kexts/XeGfxAGDC/nvrm-agdc.cpp"
import sys
p = sys.argv[1]
s = open(p).read()
s2 = s.replace('#define AGDC_FB_CLASS     "IONDRVFramebuffer"', '#define AGDC_FB_CLASS     "XeGfxIntelFramebuffer"', 1)
if s2 != s:
    open(p, 'w').write(s2)
    print("✓ nvrm-agdc.cpp: AGDC_FB_CLASS = XeGfxIntelFramebuffer yamasi uygulandi.")
PY
  export OGKM OUTROOT="$OUTROOT/kexts"
  bash "$WTL/build/build_xegfxaccel.sh"
  bash "$WTL/build/build_xegfxagdc.sh"
else
  echo "✓ Kextler zaten derlenmis, atlaniyor (--force ile yeniden derlenebilir)."
fi

# --- 7. Sisteme Kurulum + AuxKC + Runtime Aktivasyon Scriptleri ---
echo "=== [7/7] Kextler ve Metal plugin sisteme kuruluyor (AuxKC yeniden derlenecek) ==="
if [ "$HAS_INST" -eq 0 ] || [ "${1:-}" = "--force" ]; then
GPU="/Library/GPUBundles"
NVMTL="$GPU/nvmtl"
EXT="/Library/Extensions"
sudo mkdir -p "$NVMTL"

# air-runtime (libLLVM.dylib relinked to @loader_path)
LLVMLIB="$MP/libexec/llvm-20/lib"
AIR_STAGE="/tmp/air-runtime-stage"
rm -rf "$AIR_STAGE"; mkdir -p "$AIR_STAGE"
pull_dylib() {
  local src=$1 base; base=$(basename "$src")
  [ -f "$AIR_STAGE/$base" ] && return 0
  cp -L "$src" "$AIR_STAGE/$base" && chmod 755 "$AIR_STAGE/$base"
  install_name_tool -id "@loader_path/$base" "$AIR_STAGE/$base" 2>/dev/null || true
  local dep real=""
  for dep in $(otool -L "$src" | tail -n +2 | awk '{print $1}'); do
    case "$dep" in
      /opt/local/*) real="$dep" ;;
      @rpath/*) local b=${dep#@rpath/}; for d in "$LLVMLIB" "$MP/lib"; do [ -f "$d/$b" ] && { real="$d/$b"; break; }; done ;;
      *) real="" ;;
    esac
    [ -n "$real" ] || continue
    [ "$(basename "$real")" = "$base" ] && continue
    install_name_tool -change "$dep" "@loader_path/$(basename "$real")" "$AIR_STAGE/$base" 2>/dev/null || true
    pull_dylib "$real"
  done
}
pull_dylib "$LLVMLIB/libLLVM.dylib"
for f in "$AIR_STAGE"/*.dylib; do codesign -s - -f "$f" >/dev/null 2>&1 || true; done

sudo rm -rf "$GPU/NVMTLDriver.bundle.new"
sudo ditto --norsrc --noextattr "$HOME/src/XeGfx-build/plugin/NVMTLDriver.bundle" "$GPU/NVMTLDriver.bundle.new"
sudo mkdir -p "$GPU/NVMTLDriver.bundle.new/Contents/MacOS/air-runtime"
sudo cp -f "$AIR_STAGE"/*.dylib "$GPU/NVMTLDriver.bundle.new/Contents/MacOS/air-runtime/"
sudo cp -f "$HOME/src/XeGfx-build/xlate/libnvmtl_translate.dylib" "$NVMTL/libnvmtl_translate.dylib"
sudo codesign -s - -f "$NVMTL/libnvmtl_translate.dylib" >/dev/null 2>&1 || true
sudo xattr -cr "$GPU/NVMTLDriver.bundle.new"
sudo chown -R root:wheel "$GPU/NVMTLDriver.bundle.new"
sudo chmod -R u=rwX,go=rX "$GPU/NVMTLDriver.bundle.new"
sudo codesign -s - -f "$GPU/NVMTLDriver.bundle.new" >/dev/null 2>&1 || true
sudo rm -rf "$GPU/NVMTLDriver.bundle"
sudo mv "$GPU/NVMTLDriver.bundle.new" "$GPU/NVMTLDriver.bundle"

sudo tee "$GPU/nvmtl-allow.txt" >/dev/null <<'ALLOW'
!WindowServer
!Terminal
!Finder
!Dock
!System Settings
!Safari
ALLOW
sudo chmod 644 "$GPU/nvmtl-allow.txt"

# Install XeGfx.kext, XeGfxAccel.kext, XeGfxAGDC.kext, ANV, libdrm via upstream tools/install.sh
sudo XEGFX_ACCEL="$HOME/src/XeGfx-build/kexts/XeGfxAccel/26/XeGfxAccel.kext" \
     XEGFX_USERLAND="$X/prefix/lib" \
     bash "$WTL/tools/install.sh"

# Install XeGfxIntelFB.kext (patched for 0x7d518086) into /Library/Extensions and AuxKC
sudo rm -rf "$EXT/XeGfxIntelFB.kext"
sudo ditto --norsrc --noextattr "$XIFB_KEXT" "$EXT/XeGfxIntelFB.kext"
sudo chown -R root:wheel "$EXT/XeGfxIntelFB.kext"
sudo chmod -R 755 "$EXT/XeGfxIntelFB.kext"
sudo nvram -d "$GUID:xeintelfb-starts" 2>/dev/null || true
KB=/System/Library/KernelCollections/BootKernelExtensions.kc
KS=/System/Library/KernelCollections/SystemKernelExtensions.kc
KC=/Library/KernelCollections/AuxiliaryKernelExtensions.kc
KARG=(--allow-missing-kdk); [ -f /System/Library/Kernels/kernel ] && KARG+=(--kernel /System/Library/Kernels/kernel)
sudo rm -f "$KC.xifb-new"
sudo kmutil create -n aux --volume-root / "${KARG[@]}" -B "$KB" -S "$KS" --repository "$EXT" -A "$KC.xifb-new" -z
sudo mv -f "$KC.xifb-new" "$KC"
sudo kcditto >/dev/null 2>&1 || true
else
  echo "✓ Kextler ve Metal plugin zaten kurulu, AuxKC yeniden derlemesi atlaniyor (--force ile zorlanabilir)."
fi

# Create runtime activator & uninstaller
sudo mkdir -p /usr/local/bin
sudo tee /usr/local/bin/xegfx-aktif-et.sh >/dev/null <<'ACTIVATE'
#!/bin/bash
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "sudo ile calistirin: sudo /usr/local/bin/xegfx-aktif-et.sh"; exit 1; }
exec > >(tee /tmp/xegfx-aktif-et.log) 2>&1

echo "→ [1/6] XeGfx kext yukleniyor..."
kmutil load -b org.watchthelight.XeGfx || true
sysctl -w debug.xegfx_wdog=30 >/dev/null 2>&1 || true

echo "→ [2/6] XeGfx asama 1-4 (probe, bus, i915/GuC)..."
sysctl -w debug.xegfx_stage=4
echo "   results: $(sysctl -n debug.xegfx_results 2>/dev/null || echo yok)"

echo "→ [3/6] XeGfx asama 5-6 (engine exec & store)..."
sysctl -w debug.xegfx_stage=6

echo "→ [4/6] XeGfx asama 7 (Metal accelerator claim)..."
sysctl -w debug.xegfx_stage=7

echo "→ [5/6] XeGfxAccel & XeGfxAGDC bekleniyor..."
for _ in 1 2 3 4 5 6; do
  sysctl debug.nvaccelfb >/dev/null 2>&1 && break
  sleep 1
done

sysctl -w debug.xegfx_agdc=1
AGDC_ST=0
for _ in 1 2 3 4 5; do
  AGDC_ST=$(sysctl -n debug.xegfx_agdc 2>/dev/null || echo 0)
  [ "$AGDC_ST" = "1" ] && break
  sleep 1
done
if [ "$AGDC_ST" != "1" ]; then
  echo "HATA: XeGfxAGDC acilamadi (debug.xegfx_agdc=$AGDC_ST)!"
  sysctl debug.xegfx_agdc debug.xegfx_agdc_k5 debug.xegfx_results 2>/dev/null || true
  echo "Ekran guvenligi icin WindowServer yeniden baslatilmadi. /tmp/xegfx-aktif-et.log dosyasini paylas."
  exit 1
fi

sysctl -w debug.xegfx_agdc_k5=1
sysctl -w debug.nvaccelfb=1
sleep 1
sysctl -w debug.nvaccelfb=3
sysctl -w debug.nvaccel_iop=1
nvram 7C436110-AB2A-4BBB-A880-FE41995C9F82:xeintelfb-starts=%00 2>/dev/null || true

PIPED=$(sysctl -n debug.nvaccel_heads_piped 2>/dev/null || echo 0)
if [ "${PIPED:-0}" = "0" ]; then
  echo "HATA: Display pipe baglanamadi (nvaccel_heads_piped=$PIPED)!"
  sysctl debug.nvaccelfb debug.nvaccel_heads_published debug.nvaccel_heads_piped debug.xegfx_agdc debug.xegfx_agdc_fbmap 2>/dev/null || true
  sysctl -b debug.xegfx_log 2>/dev/null | tail -n 25 || true
  echo "Ekran guvenligi icin WindowServer yeniden baslatilmadi. /tmp/xegfx-aktif-et.log dosyasini paylas."
  exit 1
fi

AL=/Library/GPUBundles/nvmtl-allow.txt
cat > "$AL" <<'ALLOW'
!WindowServer
!Terminal
!Finder
!Dock
!System Settings
!Safari
ALLOW
chmod 644 "$AL"

# 90 sn Crash-Loop Korumasi: WindowServer >2 kez cokerse otomatik yazilimsal moda geri doner
cat > /tmp/xegfx-ws-guard.sh <<'GUARD'
#!/bin/bash
AL=/Library/GPUBundles/nvmtl-allow.txt
last=$(pgrep -x WindowServer | head -1)
starts=0
for _ in $(seq 1 90); do
  sleep 1
  now=$(pgrep -x WindowServer | head -1)
  if [ -n "$now" ] && [ "$now" != "$last" ]; then
    starts=$((starts + 1))
    last=$now
  fi
  if [ $starts -gt 2 ]; then
    printf '# crash-loop guard\n-WindowServer\n' > "$AL"
    exit 0
  fi
done
GUARD
nohup bash /tmp/xegfx-ws-guard.sh >/dev/null 2>&1 </dev/null &
disown || true

echo "✓ [6/6] Metal GPU hazir (piped=$PIPED)! Seffafliklar aciliyor ve WindowServer yeniden baslatiliyor..."
if [ -n "${SUDO_USER:-}" ]; then
  sudo -u "$SUDO_USER" defaults write -g com.apple.SwiftUI.DisableSolarium -bool NO || true
  sudo -u "$SUDO_USER" defaults write com.apple.universalaccess reduceTransparency -bool NO || true
  sudo -u "$SUDO_USER" defaults write com.apple.universalaccess reduceMotion -bool NO || true
fi
sleep 2
sync
old=$(pgrep -x WindowServer | head -1)
killall WindowServer || true
sleep 4
[ "$(pgrep -x WindowServer | head -1)" != "$old" ] || launchctl kickstart -k system/com.apple.WindowServer || true
ACTIVATE
sudo chmod 755 /usr/local/bin/xegfx-aktif-et.sh

sudo tee /usr/local/bin/xegfx-kaldir.sh >/dev/null <<'UNINST'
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
UNINST
sudo chmod 755 /usr/local/bin/xegfx-kaldir.sh

echo ""
echo "====================================================================="
echo "✓ GRAFIK HIZLANDIRMA KURULUMU TAMAMLANDI!"
echo "---------------------------------------------------------------------"
echo "1) Simdi bilgisayari yeniden baslatin:  sudo reboot"
echo "2) Acilinca Terminal'den su komutu calistirin:"
echo "     sudo /usr/local/bin/xegfx-aktif-et.sh"
echo "3) Giris ekrani gelecek, sifrenizi (1234) girin -> Metal + Seffaflik aktif!"
echo "   (Herhangi bir sorun olursa kurtarmak icin: sudo /usr/local/bin/xegfx-kaldir.sh)"
echo "====================================================================="
