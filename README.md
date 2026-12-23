# Lenovo IdeaPad Pro 5i (Core Ultra 9 285H) — macOS 26 Tahoe

[![macOS](https://img.shields.io/badge/macOS-26%20Tahoe%20(26.7.3)-0071e3?logo=apple&logoColor=white)](https://github.com/cnkzlyr/ideapad-pro-5i-tahoe)
[![CPU](https://img.shields.io/badge/CPU-Intel%20Core%20Ultra%209%20285H%20(Arrow%20Lake--H)-0071c5?logo=intel&logoColor=white)](https://github.com/cnkzlyr/ideapad-pro-5i-tahoe)
[![iGPU](https://img.shields.io/badge/iGPU-Intel%20Arc%20140T%20(8086%3A7D51)%20Metal%20%2B%20120Hz-00c7fd)](DOCS/GPU-HIZLANDIRMA.md)
[![OpenCore](https://img.shields.io/badge/Bootloader-OpenCore-black)](EFI/OC)

Complete OpenCore EFI, post-install scripts, local patches, and **both Offline (prebuilt) and Online (from-source)** setup guides for running **macOS 26 Tahoe** with **Metal & Vulkan iGPU acceleration**, **120 Hz**, **SLPC 2350 MHz**, **Zero-Copy Flip**, **Wi-Fi 7 (BE200)**, **Bluetooth 5.4**, and **Native GPIO I2C Touchpad** on the **Lenovo IdeaPad Pro 5i (Intel Core Ultra 9 285H / Arrow Lake-H)**.

> 🇹🇷 **Türkçe detaylı dokümantasyon ve teknik günlükler:** [`CHANGELOG.md`](CHANGELOG.md) · [`DOCS/OFFLINE-KURULUM.md`](DOCS/OFFLINE-KURULUM.md) · [`DOCS/GPU-HIZLANDIRMA.md`](DOCS/GPU-HIZLANDIRMA.md) · [`DOCS/120HZ-60HZ-COZUM.md`](DOCS/120HZ-60HZ-COZUM.md) · [`DOCS/DURUM-RAPORU.md`](DOCS/DURUM-RAPORU.md) · [`DOCS/GUNLUK-VE-TEKNIK-NOTLAR.md`](DOCS/GUNLUK-VE-TEKNIK-NOTLAR.md)

> [!IMPORTANT]
> **SMBIOS Privacy Notice:** Personal SMBIOS fields (`MLB`, `SystemSerialNumber`, `SystemUUID`, `ROM`) in [`EFI/OC/config.plist`](EFI/OC/config.plist) are **redacted**. Generate your own `MacBookPro16,2` values with [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) before signing into Apple ID / iCloud / iMessage.

---

## Hardware Compatibility Matrix

Verified on **Lenovo IdeaPad Pro 5i** running **macOS 26.7.3 (`25G342`)**:

| Component | Hardware / PCI ID | Status | Details & Driver Stack |
| :--- | :--- | :---: | :--- |
| **CPU** | Intel Core Ultra 9 285H (16C / 16T, Arrow Lake-H) | ✅ | `SSDT-PLUG-ALT` + `APIC.aml` (x2APIC) + [`IdeaPadEPP 1.1`](cpu/IdeaPadEPP) (`EPP=16`, **5.39 GHz** ST / `PL1=100W`, `PL2=115W`, fixes XCPM 100 MHz HWP unit bug) |
| **iGPU** | Intel Arc 140T (`8086:7D51`, Xe-LPG+) | ✅ | Metal + Vulkan (`WTLIntelGfx` + Mesa ANV + Patches `0001`–`0018` & `0033`–`0034`), **2880×1800 @ 120 Hz**, **SLPC 2350 MHz**, **Zero-Copy GGTT Flip** (`99.92%` cache hit, `3–8 µs` flip, `0` drops/fails), 128×128 HW cursor |
| **Wi-Fi 7** | Intel BE200 (`8086:272B`) | ✅ | `AirportItlwm-Tahoe-BE200.kext` (Eric-AirportItlwm FIX31) + `itlwm_he=1` |
| **Bluetooth** | Intel Bluetooth 5.4 (`8087:0036`) | ✅ | `IntelBluetoothFirmware` + `IntelBTPatcher` + `BlueToolFixup` |
| **Touchpad & Keyboard** | I2C HID (`8086:7778–777B`, `7750–7751`) + PS/2 | ✅ | Native `INTC105E` hardware GPIO interrupt (`VoodooGPIOMeteorLakeP`, ~112–117 Hz) + `ArrowLakeHI2C.kext` + `VoodooI2CHID` + `VoodooPS2Controller` |
| **NVMe SSD** | Internal NVMe (`1CC4:5414`) | ✅ | `NVMeFix` + `SetApfsTrimTimeout=0` |
| **Battery & Sensors** | Lenovo EC | ✅ | `VirtualSMC` + `SMCBatteryManager` + `SMCProcessor` + `YogaSMC` |
| **OLED Brightness** | Samsung `ATNA40HQ01` (2.8K 120Hz OLED) | 🟡 | DPCD AUX backlight is not yet wired in kext; works smoothly via [MonitorControl](https://github.com/MonitorControl/MonitorControl) (`CGSetDisplayTransferByTable` OLED gamma dimming) |
| **Internal Audio** | Arrow Lake-H SOF/DSP (`8086:7728`, class `0x040100`) | ❌ | SOF/DSP mode has no macOS driver. **USB-C / Bluetooth audio works natively** |
| **Sleep (S0ix)** | Modern Standby only (no BIOS S3) | ❌ | Disabled (`pmset sleep 0`, `hibernatemode 0`) to prevent wake lockups; display sleep works |
| **Thunderbolt / USB4** | Integrated USB4 | ❌ | Untested / unsupported; standard USB-A and USB-C data ports work (`USBToolBox`) |

---

## Verified GPU Telemetry Snapshot

```text
Chipset Model: Intel Arrow Lake Xe-LPG+ (0x7d51, 24576 MB Dynamic, Metal Supported)
Display:       2880 x 1800 (UI Looks like 1440 x 900 @ 120.00Hz, Liquid Glass ON)
SLPC Clocks:   debug.xegfx_gt_min=2350  boost_us=200  boost_hold_ms=5000  (67.5 → 89.8 FPS drag)
Zero-Copy:     debug.nvaccel_iop_zcflip=1  cache=99.9%+  flip_us=3..8  drop=0  fail=0
CPU (EPP 1.1): Core Ultra 9 285H — EPP=16 (0x10), 5.39 GHz ST (2.43x vs EPP=32), PL1 100W / PL2 115W
Metal Allow:   !WindowServer, !Terminal, !System Settings (iconservicesagent on CPU -> 20/20 clean icons)
HID Input:     VoodooGPIOMeteorLakeP (INTC105E) ~112–117 Hz touchpad / ~169 Hz mouse
```

---

## Installation Guide (Choose Your Path)

### Prerequisites
- macOS 26 Tahoe installed (or installer USB ready) on Lenovo IdeaPad Pro 5i (Core Ultra 9 285H).
- **SIP** set to `0xA43` (`csr-active-config`) and required boot-args (`amfi=0x80 ipc_control_port_options=0 -igfxvesa -lilubetaall itlwm_he=1 -xe120hz`) — already preconfigured in [`EFI/OC/config.plist`](EFI/OC/config.plist).
- Keep a **working OpenCore USB drive** as a recovery key before touching `/Library/Extensions` or AuxKC.

---

### Path A: Offline 1-Command Setup (Recommended — Prebuilt Binaries)

No Xcode, MacPorts, LLVM, Rust, or internet access required. Everything in [`gpu/binaries/`](gpu/binaries) is precompiled for macOS 26 Tahoe + `8086:7D51` with all local patches (`0001`–`0018`, Mesa `0033`–`0034`, `XeGfxIntelFB 0.10.1`, SLPC 2350 MHz, Zero-Copy Flip) and automatic rollback backups.

**1. Clone or download this repository** (or copy it from USB):
```sh
git clone https://github.com/cnkzlyr/ideapad-pro-5i-tahoe.git
cd ideapad-pro-5i-tahoe
chmod +x scripts/*.sh gpu/kur-offline.sh
```

**2. Install SSD EFI, System Tweaks & Touchpad** *(skip `1-ssd-efi-kur.sh` if your SSD EFI is already set up)*:
```sh
bash scripts/1-ssd-efi-kur.sh          # Copies OpenCore to SSD EFI (preserves EFI/Microsoft)
bash scripts/0-hepsi-duzelt.sh         # Quiet boot, 2880x1800, S0ix sleep guard, UI tuning
bash scripts/6-touchpad-duzelt.sh      # Arrow Lake-H I2C touchpad mapping
```

**3. Install Prebuilt GPU Acceleration Stack (Offline):**
```sh
sudo bash gpu/kur-offline.sh
```
This installs:
- `/Library/Extensions/{XeGfx,XeGfxAccel,XeGfxAGDC,XeGfxIntelFB}.kext`
- `/Library/GPUBundles/` (`NVMTLDriver.bundle` + Mesa ANV `libvulkan_intel.dylib` + `libdrm` + safe `nvmtl-allow.txt`)
- `/Library/LaunchDaemons/org.local.xegfx-autostart.plist` (automatic GPU activation on boot with panic/loop guard)
- Rebuilds `AuxiliaryKernelExtensions.kc` with automatic verification and backup in `/Library/XeGfx/offline-backup-*`.

**4. Reboot:**
At the login screen, wait ~30–60 seconds; the screen blinks once as Metal + Zero-Copy Flip + 120 Hz activate automatically.

---

### Path B: Online From-Source Build (Developers & Custom Builds)

If you want to compile every component locally (MacPorts LLVM 20, SPIRV-LLVM-Translator, Rust, libdrm, Mesa ANV, `NVMTLDriver`, and `XeGfx*` kexts) instead of using prebuilt binaries:

```sh
git clone https://github.com/cnkzlyr/ideapad-pro-5i-tahoe.git
cd ideapad-pro-5i-tahoe
chmod +x scripts/*.sh

# 1. System settings & touchpad
bash scripts/0-hepsi-duzelt.sh
bash scripts/6-touchpad-duzelt.sh

# 2. Check environment & compile full WTLIntelGfx + Mesa ANV stack (resumable)
bash scripts/4-xegfx-hazirla.sh
bash scripts/5-grafik-kur.sh
```

After the base build completes, apply the local performance & stability patch series:
- **WTLIntelGfx patches (`0001`–`0018`):** [`gpu/patches/wtlintelgfx/`](gpu/patches/wtlintelgfx)
- **Mesa ANV patches (`0033`–`0034`):** [`gpu/patches/mesa/`](gpu/patches/mesa)
- **XeGfxIntelFB patches (`0001`–`0002`):** [`gpu/patches/xegfxintelfb/`](gpu/patches/xegfxintelfb)

Then install the performance & autostart suite:
```sh
sudo bash scripts/xegfx-performans-kur.sh      # Applies 60/120Hz + HW cursor + SLPC + AGDC
sudo bash scripts/xegfx-otomatik.sh            # Enables automatic boot-time GPU activation
```

---

## USB-less SSD Boot (Dual / Triple-Boot & Lenovo UEFI Fix)

`scripts/1-ssd-efi-kur.sh` installs OpenCore alongside `EFI/Microsoft` (and Linux/Fedora if present) without touching Windows Boot Manager.

1. Run `bash scripts/1-ssd-efi-kur.sh` while booted from your OpenCore USB (add `--quiet-boot` to remove `-v`).
2. Unplug the USB and reboot. In the OpenCore picker, highlight **Macintosh HD** and press **`Ctrl + Enter`** to set it as default.
3. **Windows + BitLocker note:** Boot Windows via **`F12` → Windows Boot Manager** instead of OpenCore to avoid triggering a BitLocker recovery prompt.

### If Lenovo UEFI Keeps Skipping OpenCore (Only Boots via USB)
Some Lenovo firmware builds ignore `EFI/Boot/BOOTx64.efi` on the internal NVMe until an explicit UEFI NVRAM entry points to `\EFI\OC\OpenCore.efi`. Register it once from **Linux** or **Windows**:

- **From Linux (e.g., Fedora live/installed):**
  ```sh
  sudo efibootmgr -c -d /dev/nvme0n1 -p 1 -L "OpenCore" -l '\EFI\OC\OpenCore.efi'
  ```
- **From Windows (Admin Command Prompt):**
  ```cmd
  bcdedit /copy {bootmgr} /d "OpenCore"
  :: Use the returned {GUID} below:
  bcdedit /set {GUID} path \EFI\OC\OpenCore.efi
  bcdedit /set {fwbootmgr} displayorder {GUID} /addfirst
  ```

---

## Post-Install Tips, Diagnostics & Rollback

### Recommended Tweaks
- **OLED Brightness Control:** Install [MonitorControl](https://github.com/MonitorControl/MonitorControl) (uses macOS gamma LUT transfer tables for smooth hardware-like dimming on the OLED panel).
- **Safari 120 FPS:** Enable *Safari → Settings → Advanced → Show features for web developers*, then uncheck **Prefer Page Rendering Updates near 60fps** under *Feature Flags*.
- **UI Smoothness:** *System Settings → Accessibility → Display → Reduce Transparency* reduces Liquid Glass blur overhead on the compositor.
- **Transparent Terminal / Corrupted Icons Fix (No Reboot):** On macOS 26 Tahoe, `Terminal.app` requires `!Terminal` in `/Library/GPUBundles/nvmtl-allow.txt` (otherwise its canvas stays blank/transparent), while `!iconservicesagent` should stay **OFF** (CPU icon rendering produces 20/20 pixel-perfect icons at 0.0% idle CPU with zero texture bleeding). Run:
  ```sh
  sudo bash scripts/ikon-duzelt-rebootsuz.sh
  ```
- **Stuck in Low-Res `UEFIGraphicsFB` After Panics (`AGDC acilamadi`):** If two panics occur before `XeGfxIntelFB`'s 120 s boot guard clears, NVRAM sets `xeintelfb-starts=%02` and disables `XeGfxIntelFB`. Clear it with `sudo nvram -d xeintelfb-starts` and reboot.
- **Note on `rodgod-rr/XeGfx-intel-drivers v0.2.1-2` & `IntelHybridCores v0.5.1`:** Tested on this `285H / 7D51` laptop (see [`CHANGELOG.md`](CHANGELOG.md) & [`DOCS/DURUM-RAPORU.md`](DOCS/DURUM-RAPORU.md) Deneme #12): `XeGfxIntelFB 0.15` fails `CoreDisplay` `newUserClient (0xe00002be)` on Arrow Lake `7D51`, and `IntelHybridCores 0.5.1` triggers `_thread_setrun` ticket lock panics on Arrow Lake. Stick with this repo's `WTLIntelGfx` + `XeGfxIntelFB 0.10.1` + `IdeaPadEPP 1.1` stack.

### Verification & Live Diagnostics
```sh
bash scripts/2-donanim-kontrol.sh                                  # Hardware, kexts & boot-args overview
sudo bash scripts/xegfx-tam-teshis.sh                              # Full GPU / 120Hz / AGDC / SLPC / GGTT report
sudo bash scripts/xegfx-120hz-akicilik-fix.sh olcum                # Live HID (touchpad/mouse) Hz + flip stats
sysctl debug.xegfx_gt_act debug.nvaccel_iop_zcflip debug.nvaccel_iop_xe_stats
```

### Instant Rollback Commands
| Action | Command |
| :--- | :--- |
| Revert offline GPU install | `sudo bash gpu/kur-offline.sh geri` (then reboot) |
| Disable GPU auto-start on boot | `sudo bash scripts/xegfx-otomatik.sh kaldir` |
| Lock to steady 60 Hz (disable `-xe120hz`) | `sudo bash scripts/xegfx-120hz-akicilik-fix.sh 60hz-kilit` |
| Completely uninstall XeGfx stack | `sudo /usr/local/bin/xegfx-kaldir.sh` |

---

## Repository Structure

| Path | Description |
| :--- | :--- |
| [`EFI/`](EFI) | Working OpenCore EFI (`EFI/OC` + `EFI/Boot/BOOTx64.efi`, SMBIOS redacted) |
| [`gpu/kur-offline.sh`](gpu/kur-offline.sh) | One-command offline installer & rollback script for prebuilt GPU drivers |
| [`gpu/binaries/`](gpu/binaries) | Prebuilt `XeGfx*.kext` (`SLPC 2350 MHz` + Zero-Copy + `IntelFB 0.10.1`) & `GPUBundles.tar.xz` (`NVMTLDriver 0018` + `Mesa ANV 0034`) |
| [`gpu/patches/`](gpu/patches) | Complete reproducible patch sets: `wtlintelgfx/` (`0001`–`0018`), `mesa/` (`0033`–`0034`), `xegfxintelfb/` (`0001`–`0002`) |
| [`gpu/licenses/`](gpu/licenses) | Third-party license texts & `WTLIntelGfx-NOTICE` |
| [`scripts/`](scripts) | EFI, touchpad, online compiler, performance tuning, icon repair & diagnostic scripts |
| [`system/`](system) | `/usr/local/bin` helpers & `org.local.xegfx-autostart.plist` LaunchDaemon |
| [`DOCS/`](DOCS) | In-depth guides, audit reports, live status log & troubleshooting notes |

---

## Credits & Acknowledgments

This project stands on the shoulders of an extraordinary open-source Hackintosh, BSD, Linux, and graphics engineering community. Huge thanks to every author and maintainer below:

### GPU Acceleration, Display & Shader Translation
- **[watchthelight-labs/WTLIntelGfx](https://github.com/watchthelight-labs/WTLIntelGfx)** — Core `XeGfx`, `XeGfxAccel`, `XeGfxAGDC`, `XeGfxIntelFB`, and Metal translation stack for Intel Xe/Arc on macOS.
- **[watchthelight-labs/WTLNvidiaGfx](https://github.com/watchthelight-labs/WTLNvidiaGfx)** & **[nullmoth/nvidia-macos-driver](https://github.com/nullmoth/nvidia-macos-driver)** — Upstream `NVMTLDriver` / `IOAccelerator` / AGDC framework & Darwin userland patches.
- **[Mountainatic/ArrowWhatever](https://github.com/Mountainatic/ArrowWhatever)** — Arrow Lake / Meteor Lake zero-copy flip, SLPC GT clock control, Mesa ANV residency/pointer-push (`0033`), and colour-pipeline research.
- **[b00t0x/WhateverXe](https://github.com/b00t0x/WhateverXe)** & **[VedCloud/Meteor-Lake-Xe-LPG-Metal-Graphics](https://github.com/VedCloud/Meteor-Lake-Xe-LPG-Metal-Graphics)** — Early Meteor Lake / Arrow Lake Xe-LPG macOS graphics research.
- **[steelbrain/metal2vulkan](https://github.com/steelbrain/metal2vulkan)** — AIR-to-SPIR-V shader translator base (`libnvmtl_translate`).
- **[Mesa (ANV Vulkan)](https://gitlab.freedesktop.org/mesa/mesa)**, **[libdrm](https://gitlab.freedesktop.org/mesa/drm)** & **[KhronosGroup/SPIRV-LLVM-Translator](https://github.com/KhronosGroup/SPIRV-LLVM-Translator)** — Intel Vulkan driver and SPIR-V compiler toolchain.
- **[FreeBSD drm-kmod](https://github.com/freebsd/drm-kmod)**, **[FreeBSD src (LinuxKPI)](https://github.com/freebsd/freebsd-src)**, **[linux-firmware](https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git)** (`mtl_guc_70.bin`), and **[NVIDIA/open-gpu-kernel-modules](https://github.com/NVIDIA/open-gpu-kernel-modules)** — Kernel DRM/i915/GuC firmware and acceleration headers.
- **[Goldfish64/UEFIGraphicsFB](https://github.com/Goldfish64/UEFIGraphicsFB)** — Early-boot VESA/GOP framebuffer fallback.

### Bootloader, Core Kexts & CPU
- **[Acidanthera](https://github.com/acidanthera)** — [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg), [Lilu](https://github.com/acidanthera/Lilu), [VirtualSMC](https://github.com/acidanthera/VirtualSMC) (`SMCBatteryManager`, `SMCProcessor`, `SMCLightSensor`, `SMCSuperIO`), [NVMeFix](https://github.com/acidanthera/NVMeFix), [RestrictEvents](https://github.com/acidanthera/RestrictEvents), [BrightnessKeys](https://github.com/acidanthera/BrightnessKeys), [BrcmPatchRAM](https://github.com/acidanthera/BrcmPatchRAM) (`BlueToolFixup`), [VoodooPS2](https://github.com/acidanthera/VoodooPS2), [AppleALC](https://github.com/acidanthera/AppleALC), [WhateverGreen](https://github.com/acidanthera/WhateverGreen), [DebugEnhancer](https://github.com/acidanthera/DebugEnhancer).
- **[b00t0x/CpuTopologyRebuild](https://github.com/b00t0x/CpuTopologyRebuild)** — Hybrid P-core / E-core topology scheduling for modern Intel CPUs.

### Networking, Input, USB & Utilities
- **[OpenIntelWireless/itlwm](https://github.com/OpenIntelWireless/itlwm)** & **Ersiter / Eric-AirportItlwm** — Native macOS 26 Tahoe Wi-Fi 7 (`BE200`) support (`FIX31`).
- **[OpenIntelWireless/IntelBluetoothFirmware](https://github.com/OpenIntelWireless/IntelBluetoothFirmware)** — `IntelBluetoothFirmware` & `IntelBTPatcher`.
- **[VoodooI2C/VoodooI2C](https://github.com/VoodooI2C/VoodooI2C)** (`VoodooI2C`, `VoodooI2CHID`, `VoodooGPIO`, `VoodooInput`) & **ArrowLake I2C (`ArrowLakeHI2C`)** — Native `INTC105E` hardware GPIO I2C touchpad support.
- **[USBToolBox/kext](https://github.com/USBToolBox/kext)** — `USBToolBox` & `UTBDefault` USB mapping.
- **[zhen-zen/YogaSMC](https://github.com/zhen-zen/YogaSMC)** — Lenovo IdeaPad/Yoga EC integration.
- **[laobamac/SimpleHDA](https://github.com/laobamac/SimpleHDA)** — Audio fallback research.
- **[MonitorControl/MonitorControl](https://github.com/MonitorControl/MonitorControl)** — Smooth OLED gamma brightness control.
- **[RehabMan / CorpNewt](https://github.com/corpnewt)** — ACPI / SMBIOS / Hackintosh community tooling (`NullEthernet`, `AppleMCEReporterDisabler`, `GenSMBIOS`).

---

## Licenses

- Original scripts and documentation in this repository are provided for personal/community use.
- Prebuilt binaries under [`gpu/binaries/`](gpu/binaries) retain their respective upstream licenses (full notices in [`gpu/licenses/`](gpu/licenses)):
  - **WTLIntelGfx** (`shim/`, `XeGfxIntelFB`, build tools): **BSD 2-Clause**
  - **Mesa ANV**, **libdrm**, **i915/DRM**, **NVIDIA open-gpu-kernel-modules headers**: **MIT**
  - **FreeBSD LinuxKPI / kernel headers**: **BSD**
  - **Shader Translator (`libnvmtl_translate`)**: **LGPL-3.0**
  - **NVMTLDriver plugin, XeGfxAccel, XeGfxAGDC & Zero-Copy Flip** (derived from `nullmoth/nvidia-macos-driver` & `Mountainatic/ArrowWhatever`): **PolyForm Noncommercial 1.0.0** — *strictly non-commercial use; preserve notices*.
- Kexts in [`EFI/OC/Kexts/`](EFI/OC/Kexts) remain under their respective upstream open-source licenses.
