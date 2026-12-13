# Heavy Gear II — Apple Silicon (`arm64`) via DAISY

Clean patches, uncompressed Win32 replacement stubs (`anet2.dll`, `Dxver.dll`), and launch scripts for recompiling **Heavy Gear II** (1999) into a native Apple Silicon (`arm64`) macOS app using [`nullmoth/daisy`](https://github.com/nullmoth/daisy).

> **Legal Notice:** This repository contains **only original patches, clean-room replacement stubs, and documentation**. It contains **zero** copyrighted *Heavy Gear II* assets, disc images, executables, or commercial DLLs. You must supply your own legal copy of the game.

---

## Repository Contents

| Path | Description |
| :--- | :--- |
| `builder-app/` | Native Apple Silicon SwiftUI GUI (`HG2 Mac Builder.app`) supporting **Extracted Game Folders**, **`.iso` disc images** (auto-mounted read-only with `hdiutil` and extracted cleanly), and **`.bin`/`.cue` discs** (split + WAV extraction via `bchunk` + `ffmpeg`). |
| `Launch Heavy Gear 2.command` | Interactive launcher that prompts `Enable Metal Performance HUD? [y/N]:` (`MTL_HUD_ENABLED=1`) and launches `Heavy Gear 2.app` from `HeavyGear2_Extracted`. |
| `patches/daisy-hg2-arm64.patch` | Complete diff against [`nullmoth/daisy`](https://github.com/nullmoth/daisy) `v1.3` (`ad7f83d`). |
| `patches/daisy-files/runtime/d3d6.m` | Direct3D 6 (`IDirect3D3`/`IDirect3DDevice3`) -> Metal backend with `CAMetalLayer` presentation (`MTL_HUD_ENABLED=1` support) and per-primitive 9-zone 4K HUD scaling. |
| `patches/daisy-files/runtime/ddraw_priv.h` | Shared DirectDraw <-> Direct3D 6 internal struct definitions. |
| `patches/apply_daisy_patches.sh` | Applies `daisy-hg2-arm64.patch` and installs `d3d6.m` / `ddraw_priv.h` onto a `daisy` `v1.3` (`ad7f83d`) checkout. |
| `patches/history/` | Incremental development diffs captured during bring-up. |
| `stubs/anet2_stub.{c,def}` | Minimal uncompressed 32-bit x86 (`__cdecl`) single-player stub replacing the runtime-packed `anet2.dll`. |
| `stubs/dxver_stub.{c,def}` | Minimal uncompressed 32-bit x86 (`__cdecl`/`__stdcall`) DirectX 6.1 version stub replacing `Dxver.dll`. |

---

## Key Runtime Improvements Enabled on Apple Silicon

- **Direct3D 6 -> Metal (`runtime/d3d6.m`):** Native Metal fixed-function pipeline, Z-buffer, texture/color-key/blend-mode support, and `CAMetalLayer` presentation (`presentDrawable:`) compatible with `MTL_HUD_ENABLED=1`.
- **4K (`3840x2160`) Fullscreen + HUD Scaling:** Advertises `2560x1440` and `3840x2160` in `EnumDisplayModes` (`runtime/ddraw.m`), patches `hg2sim.dll`'s hardcoded `1600x1200` resolution-table slots to `3840x2160` in memory (`runtime/loader.c`), bumps `dwMaxTextureWidth`/`Height` to `4096`, and scales 2D cockpit HUD primitives (`2.5x` default at 4K, overridable via `DAISY_HUD_SCALE`).
- **Indeo 5 `.AVI` Cutscenes (`runtime/client_misc.c`):** Implements DirectShow `CLSID_AMMultiMediaStream` (`{49c47ce5}`) + `AVIFIL32` decoding via Homebrew `ffmpeg` (`IV50`) and Core Audio `AudioQueue`.
- **3D SFX & Red Book CD Music (`runtime/dsound.c`, `runtime/client_misc.c`, `runtime/loader.c`):** `CoCreateInstance(CLSID_DirectSound)`, `mmio*`, primary/secondary DirectSound mixing, `earpds.dll` reload fix, virtual CD-Audio `WINMM.dll!mixer*`, and Red Book `mciSendCommandA` (`AudioQueue`) playback for tracks `02..19`.
- **macOS `arm64` Compatibility (`runtime/lowheap.c`, `w64/user32.m`, `runtime/crt32.c`):** 16 KB page rounding (`0x4000`) on `arm64`, true fullscreen Dock/menu-bar hiding, DirectInput / mouse capture fixes, CD-ROM drive checks (`GetLogicalDriveStringsA`, `GetVolumeInformationA`), and `EOF` handling.

---

## GUI App (`HG2 Mac Builder.app`)

Pre-built binaries are published on [GitHub Releases](https://github.com/danmax007-max/daisy-heavy-gear-2-macos/releases), or can be built locally with `./builder-app/build_builder_app.sh`.

**Supported Input Sources:**
- **Extracted Game Folder:** Point directly to an already-installed/extracted *Heavy Gear II* directory (plus an optional `Music/` folder for `track02.wav`–`track19.wav`).
- **ISO Disc Image (`.iso`):** Automatically mounted read-only via `hdiutil`, unpacked (via `unshield` / flat layout copy) into `~/Library/Application Support/HG2MacBuilder/HeavyGear2_Extracted`, staged with `SETUP/LOOP.WAV`, and always cleanly detached even on error.
- **BIN/CUE Disc Image (`.bin` + `.cue`):** When `bchunk` (`brew install bchunk`) is installed, splits out the data `.iso` and converts `track02`–`track19` Red Book audio to WAV automatically before building.

---

## Reproduction Guide

### 1. Prerequisites
- macOS on Apple Silicon (`arm64`)
- Homebrew tools: `bchunk`, `unshield`, `mingw-w64` (`i686-w64-mingw32-gcc`), `ffmpeg`
- Python 3 virtual environment set up for `nullmoth/daisy` (`daisy-venv`)

### 2. Extract Game Assets & Convert CD Tracks
From your legal *Heavy Gear II* `.bin`/`.cue` disc image:
1. Convert tracks with `bchunk Heavy_Gear2.bin Heavy_Gear2.cue Heavy_Gear2_track`.
2. Install/extract game files into `HeavyGear2_Extracted/` (ensuring `SETUP/LOOP.WAV` is copied to `Output/CD_D/SETUP/LOOP.WAV`, and TrueType fonts are available under `Output/WINDOWS/fonts/`).
3. Convert `Heavy_Gear2_track02.cdr`..`track19.cdr` (`s16le`, `44100 Hz`, stereo) with `ffmpeg` into `HeavyGear2_Extracted/Music/track02.wav`..`track19.wav`.
4. Set `ScreenResolutionWH	3840	2160` (and desired audio levels) in `HeavyGear2_Extracted/Shell/texts/OPTIONS.CFG`.

### 3. Build Replacement Stub DLLs
Back up the originals first, then compile with `i686-w64-mingw32-gcc`:
```sh
i686-w64-mingw32-gcc -m32 -O2 -shared -nostdlib -Wl,--entry,_DllMain@12 \
  stubs/anet2_stub.c stubs/anet2_stub.def \
  -o HeavyGear2_Extracted/anet2.dll

i686-w64-mingw32-gcc -m32 -O2 -shared -nostdlib -Wl,--entry,_DllMain@12 \
  stubs/dxver_stub.c stubs/dxver_stub.def \
  -o HeavyGear2_Extracted/Dxver.dll
```

### 4. Apply DAISY Patches & Build `Heavy Gear 2.app`
```sh
./patches/apply_daisy_patches.sh ./daisy

cd daisy
DAISY_ARCH=arm64 MACOSX_DEPLOYMENT_TARGET=13.0 \
  ../daisy-venv/bin/python -I -B tools/build.py \
  ../HeavyGear2_Extracted \
  ../Output/build_cache \
  "Heavy Gear 2.exe" --auto --arch arm64

codesign -s - -f --deep ../Output/"Heavy Gear 2.app"
```

### 5. Launch
Double-click `Launch Heavy Gear 2.command` or run from Terminal:
```sh
./"Launch Heavy Gear 2.command"
```
You will be prompted `Enable Metal Performance HUD? [y/N]:` before entering fullscreen at `3840x2160`.

---

## Automated Rebuild with Google Antigravity

If you deleted local build artifacts (`daisy/`, `daisy-venv/`, `Output/`) or cloned [`danmax007-max/daisy-heavy-gear-2-macos`](https://github.com/danmax007-max/daisy-heavy-gear-2-macos) on a fresh Apple Silicon Mac and placed your extracted game files in `./HeavyGear2_Extracted` (plus ripped CD tracks `./HeavyGear2_Extracted/Music/track02.wav`..`track19.wav`), paste this prompt into **Google Antigravity** inside the repository root:

````markdown
Rebuild Heavy Gear II (`Heavy Gear 2.app`, Apple Silicon `arm64`) inside the current repository workspace (`$PWD`), which is a clone of `danmax007-max/daisy-heavy-gear-2-macos`. Execute each step and verify outputs:

1. **Check Prerequisites & User Game Files:**
   - Verify Xcode Command Line Tools (`xcode-select -p`), `python3`, `git`, Homebrew `ffmpeg` (`/opt/homebrew/bin/ffmpeg`), and `i686-w64-mingw32-gcc` (`brew install mingw-w64` if missing).
   - Confirm `./HeavyGear2_Extracted/Heavy Gear 2.exe`, `hg2sim.dll`, `shell.dll`, and `./HeavyGear2_Extracted/Music/track02.wav`..`track19.wav` exist (stop and tell me what is missing if any original game files are absent).

2. **Prepare `nullmoth/daisy` (`ad7f83d`), Venv & Runtime Patches:**
   - If `./daisy` is not present, clone `https://github.com/nullmoth/daisy.git` into `./daisy` and check out commit `ad7f83d`.
   - Run `./patches/apply_daisy_patches.sh ./daisy` to apply `./patches/daisy-hg2-arm64.patch` and copy `d3d6.m` / `ddraw_priv.h` into `./daisy/runtime/`.
   - Create `./daisy-venv` with `python3 -m venv ./daisy-venv` and install DAISY's Python dependencies (`pip install -r ./daisy/requirements.txt` or packages required by `tools/build.py`).

3. **Compile Stubs, Configure 4K & Build `Heavy Gear 2.app` (`arm64`):**
   - Back up original `HeavyGear2_Extracted/anet2.dll` and `HeavyGear2_Extracted/Dxver.dll` into `./Backup_Packed/` if not already backed up, then compile our clean-room stubs:
     - `i686-w64-mingw32-gcc -m32 -O2 -shared -nostdlib -Wl,--entry,_DllMain@12 stubs/anet2_stub.c stubs/anet2_stub.def -o HeavyGear2_Extracted/anet2.dll`
     - `i686-w64-mingw32-gcc -m32 -O2 -shared -nostdlib -Wl,--entry,_DllMain@12 stubs/dxver_stub.c stubs/dxver_stub.def -o HeavyGear2_Extracted/Dxver.dll`
   - Ensure `HeavyGear2_Extracted/Shell/texts/OPTIONS.CFG` has `ScreenResolutionWH	3840	2160` and `ColorDepth	16`.
   - Stage CD check asset (`Output/CD_D/SETUP/LOOP.WAV`, symlink `Output/drive_d -> Output/CD_D`, `Output/data -> ../HeavyGear2_Extracted`) and fonts in `Output/WINDOWS/fonts/` (`arial.ttf`, `Eum_____.ttf`, `Eub_____.ttf`, `s017016d.ttf` if present).
   - Run `cd daisy && DAISY_ARCH=arm64 MACOSX_DEPLOYMENT_TARGET=13.0 ../daisy-venv/bin/python -I -B tools/build.py ../HeavyGear2_Extracted ../Output/build_cache "Heavy Gear 2.exe" --auto --arch arm64`, verify `Output/Heavy Gear 2.app` builds cleanly, and ad-hoc sign it with `codesign -s - -f --deep "../Output/Heavy Gear 2.app"`.

4. **Update Launcher & Run 6-Second Smoke Check:**
   - Update `./Launch Heavy Gear 2.command` so its `cd` and `exec` paths match the current workspace directory (`$PWD`) while keeping the `Enable Metal Performance HUD? [y/N]:` prompt (`MTL_HUD_ENABLED=1`), and run `chmod +x "./Launch Heavy Gear 2.command"`.
   - Launch `PE2_WINDOWED=1 PE2_TRACE=1 DAISY_DD_TRACE=1 "./Output/Heavy Gear 2.app/Contents/MacOS/HeavyGear2"` for 6 seconds, then terminate cleanly (`NO_STRAY_PROCS`) and confirm `d3d6: Metal Direct3DDevice3 created (3840x2160)` succeeds with zero errors.
````
