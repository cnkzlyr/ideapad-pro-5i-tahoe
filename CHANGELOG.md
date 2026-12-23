# Changelog

All notable milestones, hardware fixes, benchmarks, and compatibility test results for **Lenovo IdeaPad Pro 5i (Core Ultra 9 285H / Intel Arc 140T `8086:7D51`) on macOS 26 Tahoe (`26.7.3 / 25G342`)**.

For full Turkish technical logs and trial-by-trial diagnostics, see [`DOCS/DURUM-RAPORU.md`](DOCS/DURUM-RAPORU.md) and [`DOCS/DEGISIKLIK-GECMISI.md`](DOCS/DEGISIKLIK-GECMISI.md).

---

## [2026-12-24] — Transparent Terminal & Dock Icon Root-Cause Fixes, Liquid Glass 120 Hz Tuning & `rodgod-rr` Arrow Lake Audit

### Fixed
- **Transparent / Blank Terminal (`Terminal.app`) under macOS 26 Tahoe:**
  - *Root cause:* macOS 26 `Terminal.app` links `libswiftMetal.dylib` and renders its text canvas through Metal when `XeGfxAccel` is present. When `!Terminal` was missing from `/Library/GPUBundles/nvmtl-allow.txt`, `NVMTLDriver` refused Metal initialization and left the entire Terminal canvas completely transparent/empty (while titlebar and scrollbar still drew).
  - *Fix:* Added `!Terminal` (and `!System Settings`) to `/Library/GPUBundles/nvmtl-allow.txt`. Verified via `lsof` that Terminal loads `NVMTLDriver` + `libvulkan_intel.dylib` + `libnvmtl_translate.dylib` with zero errors.
- **Corrupted / Texture-Bleeding Dock & App Icons (`Safari`, `System Settings`, `iPhone Mirroring`, `Notes`, `Claude`, `UYAP`, `Terminal`):**
  - *Root cause:* Two combined issues:
    1. Having `!iconservicesagent` in `nvmtl-allow.txt` caused consecutive Tahoe Liquid Glass icons rendered on Arrow Lake `NVMTLDriver` / Mesa ANV to bleed pixels into each other (`Safari → Messages → Maps → Photos`, `iPhone Mirroring → System Settings`, `Notes → Claude/UYAP`).
    2. `iconservicesagent` and `iconservicesd` ignore `SIGTERM` (`killall`), so soft restarts kept the stale binary and corrupted cache open in memory.
  - *Fix:* Removed `!iconservicesagent` from `/Library/GPUBundles/nvmtl-allow.txt` (verified list is now `!WindowServer`, `!Terminal`, `!System Settings`), updated [`scripts/ikon-duzelt-rebootsuz.sh`](scripts/ikon-duzelt-rebootsuz.sh) and [`gpu/kur-offline.sh`](gpu/kur-offline.sh) to force-restart with `killall -9 iconservicesagent iconservicesd` and clear `/private/var/folders/*/*/C/com.apple.iconservices*` + `/Library/Caches/com.apple.iconservices.store`. Visually verified **20/20 Dock icons 100% pixel-perfect**, `0` `TextureIOError`, and `0.0%` idle CPU (plus pre-warming all 315 `.app` / `.appex` icons).
- **NVRAM `xeintelfb-starts` Boot Guard Troubleshooting Documented:**
  - If two panics occur before `XeGfxIntelFB`'s 120 s boot guard clears, NVRAM sets `xeintelfb-starts=%02` and `XeGfxIntelFB` declines to load (`AGDC acilamadi`, falling back to 1x `UEFIGraphicsFB`). Recovery: `sudo nvram -d xeintelfb-starts` + reboot.

### Performance Improvements (No-Reboot, Liquid Glass Kept ON)
- **SLPC GPU Boost & `IdeaPadEPP` Tuning:**
  - Updated [`scripts/xegfx-autostart.sh`](scripts/xegfx-autostart.sh) to `debug.nvaccel_iop_xe_boost_us=200` (was `1000`) and `debug.nvaccel_iop_xe_boost_hold_ms=5000` (was `1500`) to prevent GPU clock dips to 800–900 MHz during scrolling/dragging.
  - Updated [`cpu/epp-kur.sh`](cpu/epp-kur.sh) default `/Library/XeGfx/epp.value` from `32` (`0x20`) to `16` (`0x10`).
  - Measured A/B benchmarks (with **Liquid Glass ON**, `reduceTransparency=0`, `2880×1800 @ 120.00 Hz`):
    - **Pure `CVDisplayLink` 120 Hz Window Drag FPS:** `67.5 FPS` (`mark_us=5.01 ms`) → **`89.8 FPS` (+33%, `mark_us=4.11 ms`, `flip_us=4 µs`, `drop=0`, `fail=0`)**.
    - **Native C CPU Benchmark (`100M sqrt` ST / `16×100M` 16T):** `EPP=32` (`475.0 ms` ST / `319.7 ms` 16T) → **`EPP=16` (`195.8 ms` ST — 2.43× faster / `255.6 ms` 16T — +25% faster, `6.26 Gops/s`)**.
  - Added snappy UI animation defaults (`NSWindowResizeTime=0.001`, `expose-animation-duration=0.1`, `QLPanelAnimationDuration=0`, `DisableAllAnimations=true`) while preserving Liquid Glass translucency.

### Upstream Compatibility Tests on Arrow Lake (`Core Ultra 9 285H` / `8086:7D51`)
- **`rodgod-rr/XeGfx-intel-drivers v0.2.1-2` (Tested — Not Ready for `8086:7D51` yet):**
  - `XeGfx.kext` initialized Arrow Lake `8086:7D51` cleanly to stage 7 (`mtl_guc_70.bin` 70.83.0, all 3 engines `rcs0/bcs0/ccs0` OK) and loaded `NVMTLDriverXe.bundle`.
  - However, `XeGfxIntelFB 0.15` failed `CoreDisplay` handshake (`GFX0-0x301-A: newUserClient failed: 0 0xe00002be`), causing `WindowServer` `CoreDisplay::Assert` (`CGXMappedDisplayStart`) `SIGABRT` crash loops every 10 s (stuck at ~25% Apple logo). Reverted cleanly to our proven `WTLIntelGfx` + `XeGfxIntelFB 0.10.1` stack.
- **`rodgod-rr/IntelHybridCores v0.5.1` (Tested — Unstable on Arrow Lake `285H`):**
  - Detected all 6 P-cores (`hw.perflevel0`) + 10 E/LP-E cores (`hw.perflevel1`) and passed `debug.hc_selftest`, but triggered two identical kernel panics within 6–8 minutes under load/mode 4: `Ticket lock ... is unexpectedly not owned by thread @lock_ticket.c:164` inside `_thread_setrun + 0xc65`. Removed cleanly from SSD EFI.

---

## [2026-12-19] — `IdeaPadEPP 1.1`, SLPC 2350 MHz + Zero-Copy `XeGfx.kext`, Native `INTC105E` GPIO & Patch `0018` / Mesa `0034`

- **`IdeaPadEPP 1.1` ([`cpu/IdeaPadEPP`](cpu/IdeaPadEPP)):** Fixed macOS XCPM HWP 100 MHz unit bug on Arrow Lake (`54 × 62 MHz ≈ 3.3 GHz` cap & `0.5 GHz` stuck cores → **5.39 GHz** single-thread, **4.52 GHz** 16T P-cores, **4.14 GHz** 16T E-cores, `PL1=100W / PL2=115W`).
- **SLPC 2350 MHz + Zero-Copy `XeGfx.kext`:** Rebuilt from FreeBSD `drm-kmod` (`c16de0f`) with embedded `mtl_guc_70.bin`, `xgGtMin`, and `xgFlip*` (`99.92%` GGTT cache hit, `3–8 µs` flip).
- **Native `INTC105E` GPIO Touchpad:** Hardware GPIO interrupt (`VoodooGPIOMeteorLakeP`, ~112–117 Hz) without `-vi2c-force-polling`.
- **Patch `0018` + Mesa `0034`:** Restricted aggressive `NVMTLDriver` / ANV optimizations (`arena`, `bpark`, `desc_recycle`, `hc`, `submitahead`, `SSBO/PTR push`) to `WindowServer` only.
- **OLED Brightness:** Verified `MonitorControl 4.4.0` via `CGSetDisplayTransferByTable`.

---

## [2026-12-02 – 2026-12-03] — 60/120 Hz Smoothness Suite (`0001`–`0017`), `XeGfxIntelFB 0.10.1` & Offline Installer

- Ported zero-copy flip (`0001`–`0004`), 120 Hz VRR timing (`0005`–`0006`), async worker surface marks (`0007`), AGDC K5 BGRA/colour stages (`0008`), 4-slot GGTT cache + hybrid vblank latch (`0009`), SLPC GT clock floor (`0010`), `VK_KHR_global_priority` (`0011`), opt-shadow Tile4+CCS + host cache + descriptor recycle (`0012`–`0017`).
- Built `XeGfxIntelFB 0.10.1` (128×128 HW cursor on any GOP base, Pipe A live `2880×1800` `NVRMTiming`, adaptive VBL, `-xe120hz` native 120.00 Hz boot).
- Added prebuilt offline installer [`gpu/kur-offline.sh`](gpu/kur-offline.sh) and panic-guarded LaunchDaemon [`scripts/xegfx-autostart.sh`](scripts/xegfx-autostart.sh).
