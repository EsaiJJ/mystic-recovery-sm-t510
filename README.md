# MysticRecovery for Samsung Galaxy Tab A 10.1 (SM-T510 / gta3xlwifi)

MysticRecovery is a PitchBlack/Mystic-themed recovery for the Samsung Galaxy
Tab A 10.1" 2019 Wi-Fi tablet (SM-T510, `gta3xlwifi`, Exynos 7904).

This repository now contains only the supported arm64 image rebuild path. The
image is assembled from the proven TWRP `3.7.1_12` ARM64 kernel, DTBO, ramdisk
and userspace, then overlaid with the full PitchBlack/Mystic `twres` theme.
The failed 32-bit PBRP source-build files were removed.

## Status

**First working recovery: hardware-verified on SM-T510.**

- Supported image: `dist/MysticRecovery-gta3xlwifi-arm64-1.0.img` and its Odin
  `tar`/`tar.md5` package.
- Verified after flashing the current build:
  - boots directly to recovery and stays there (restart count `1`, no loop);
  - `ro.twrp.version=3.7.1_12` (internal engine version, intentional);
  - `ro.mystic.brand=MysticRecovery`;
  - `ro.mystic.version=0.1.0` (version shown in the UI);
  - `sys.usb.config=mtp,adb` on boot (standard MTP + ADB, active by default);
  - no parser, string-resource, unknown-action or `E:` errors in
    `/tmp/recovery.log`;
  - byte-accurate readback hash matches the built image;
  - the ROM ZIP in `/sdcard/MysticRecovery/` is untouched.
- The old `Mystic-Recovery-gta3xlwifi-1.0.*` artifacts are legacy 32-bit
  builds. Do not flash them on this tablet.
- The failed source-build wrapper, device tree, local manifest, rebrand
  scripts and legacy GitHub Actions workflow were removed from this repository.

Current verified SHA256 values are recorded in `dist/SHA256SUMS.arm64`:

```text
ba985ff521855b8bab32b058ec0eb53b620ccb29f67c7c9e21ef67120d8ee868  MysticRecovery-gta3xlwifi-arm64-1.0.img
a87bba2d7df5c1baffd1fbe239006a38ee1aaad8bdc0ef8419395d118ba68c9c  MysticRecovery-gta3xlwifi-arm64-1.0.tar
80392117b147460510a982c5938d3cbdd5a0d2a2f9dee485a7e9fd6dc02bb9a6  MysticRecovery-gta3xlwifi-arm64-1.0.tar.md5
073ebd0e63b83ceb4b760fe7bfafddbb88b4c241a340868ffd6292faf527b865  MysticRecovery-gta3xlwifi-arm64-1.0-flashable.zip
```

## What is in the working image

- Full PitchBlack/Mystic `twres` layout, fonts, icons and button artwork.
- Centered Mystic boot splash and recovery logo.
- Clean home grid and reboot menu; dead PBRP-only actions were removed.
- Settings wired to real TWRP options.
- Explorer fixes: working ZIP/IMG selection pages and storage-list placement.
- Tools page with **built-in recovery utilities only**; no bundled ZIPs are
  required:
  - Terminal
  - File Manager
  - ADB Sideload
  - Copy Logs
  - Screenshot
  - Reload Theme
  - Fix Contexts
  - Flash Current Recovery
  - Open Recovery Script
  - Decrypt Data
  - More Features
- A dedicated **More Features** page with popular engine-only controls:
  - Enable / Disable ADB (standard `mtp,adb` mode)
  - Enable / Disable Fastboot
  - Fix Permissions
  - Reset Settings
  - Mount Data / Unmount Data
  - Mount System / Unmount System
  - USB Mount / USB Unmount
  - Screen Off
  - Reboot to Download Mode
  - Max Brightness
  - Keep Screen On
- Small generated glyph icons for the new controls, so every card stays the
  same size and no artwork is oversized.
- A compact brightness slider in the top status bar, immediately right of the
  battery/Celsius readout. It applies brightness while dragging and keeps
  Max Brightness in sync.
- Green **ON** / red **OFF** indicators for ADB and Fastboot on Tools, More
  Features and Settings, so an accidental toggle is immediately visible. ADB
  reads **ON** by default because standard MTP + ADB is already active.
- Filler sub-header text was removed from Tools and More Features; the pages
  show only controls and state.
- **Power + Volume Down** takes a screenshot from any page. Verified screenshots
  are saved to `/sdcard/Pictures/Screenshots/`.
- English backup-summary strings added, so backup screens no longer show `E:`
  string errors.
- Shared pages return to the screen that opened them: Tools entries go back to
  Tools, Advanced entries go back to Advanced.

## Device facts

| Item | Value |
| --- | --- |
| Model | SM-T510 |
| Codename | `gta3xlwifi` |
| SoC | Exynos 7904 |
| Recovery hardware name | `exynos7904` |
| Board name | `SRPSA25A005RU` |
| Supported userspace | ARM64 / `arm64-v8a` |
| Kernel | `4.4.302-g00e4b948-dirty` from the known-good SM-T510 recovery |
| DTBO | matching 163,840-byte DTBO from the same image |
| TWRP theme resolution | 1080 x 1920 |
| Boot image | kernel base `0x10000000`, page size 2048, header v1 |
| Recovery partition | 45 MiB (`0x02D00000`) |
| Boot cmdline | `androidboot.hardware=exynos7904 androidboot.selinux=enforcing buildvariant=eng` |

## Host requirements

- Linux host with `python3`, `cpio`, `xz`, `zip`, `tar`, `md5sum`, `sha256sum`.
- The known-good ARM64 TWRP image for this tablet.
- The Mystic/PBRP image that carries the desired theme resources.
- A source tree with `system/tools/mkbootimg/mkbootimg.py` (the PBRP tree from a
  prior sync is sufficient; no rebuild or `repo sync` is required).

## Building the supported arm64 image

`repo sync` is **not** run and the PBRP userspace is **not** rebuilt.

```bash
export MYSTIC_SRC="$HOME/mystic-src"
export JOBS=8

./build_mystic_arm64.sh
```

Overrides, if the inputs live elsewhere:

```bash
export MYSTIC_GOOD_TWRP="/path/to/twrp-3.7.1_12-gta3xlwifi-arm64.img"
export MYSTIC_THEME_IMAGE="/path/to/Mystic-Recovery-gta3xlwifi-1.0.img"
export MYSTIC_ARM64_WORK="/tmp/mystic-arm64-recovery"
```

The script:

1. extracts the known-good kernel, DTBO and ramdisk;
2. keeps the proven `exynos7904` init rc, fstab, vendor services and ARM64
   binaries;
3. installs the full PitchBlack/Mystic `twres` layout, removes actions that the
   stock TWRP 3.7.1 engine cannot implement, rewrites visible
   `TWRP`/`TeamWin`/`PitchBlack`/`PBRP` strings to **MysticRecovery**,
   regenerates splash/logo/lock/button art with Mystic branding, and sets the
   displayed version to `0.1.0`;
4. replaces the ZIP-dependent Tools cards with real built-in recovery actions;
5. rebuilds the boot image with the original header values and appends the
   `SEANDROIDENFORCE` trailer;
6. packages an Odin tar/tar.md5, a flashable zip and `dist/SHA256SUMS.arm64`.

Expected outputs:

```text
dist/MysticRecovery-gta3xlwifi-arm64-1.0.img
dist/MysticRecovery-gta3xlwifi-arm64-1.0.tar
dist/MysticRecovery-gta3xlwifi-arm64-1.0.tar.md5
dist/MysticRecovery-gta3xlwifi-arm64-1.0-flashable.zip
dist/SHA256SUMS.arm64
```

Verify the package:

```bash
cd dist && sha256sum -c SHA256SUMS.arm64
```

## Flashing

1. Back up anything important.
2. Boot the tablet into Download Mode: power off, then hold **Volume Up +
   Volume Down** while connecting USB.
3. In Odin, put this file in **AP**:
   `dist/MysticRecovery-gta3xlwifi-arm64-1.0.tar`
4. Leave **Re-Partition** unchecked.
5. Flash, then boot directly to recovery with **Power + Volume Up**.

For a recovery-only ADB flash from a working recovery:

```bash
adb push dist/MysticRecovery-gta3xlwifi-arm64-1.0.img /tmp/mystic-final.img
adb shell dd if=/tmp/mystic-final.img of=/dev/block/by-name/recovery bs=4096 conv=fsync
adb reboot recovery
```

Do not flash the legacy 32-bit `Mystic-Recovery-gta3xlwifi-1.0.tar`.

A recovery-only flash cannot fix an Android bootloop caused by `boot`,
`system` or `vendor`. If Android still bootloops after a correct recovery-only
flash, reflash the matching AP/boot or full ROM.

## Branding details

- Visible name: **MysticRecovery**.
- Accent: **`#7C4DFF`**.
- Displayed version: **0.1.0**.
- Internal recovery engine version remains `3.7.1_12` so the proven TWRP
  binary is preserved.
- Legacy theme/tool payload path: **`/sdcard/Mystic`**. The supported recovery
  does not require `/sdcard/Mystic/tools` ZIPs.
- Flashable ZIP prefix: **`Mystic-`**.
- Copyright and license lines are preserved.

Branding is applied inside `build_mystic_arm64.sh`; there is no separate
rebrand step in this repository.

## Repository layout

```text
build_mystic_arm64.sh    supported arm64 image rebuild script
scripts/mystic_assets.py Pillow splash/logo/button generator used by the build
README.md                this document
```

The failed legacy build wrapper, device tree, local manifest, rebrand scripts
and GitHub Actions build workflow were removed. Build locally with
`./build_mystic_arm64.sh`.

## Known limitations

- The arm64 image reuses the kernel, DTBO and recovery engine from the known-good
  TWRP release; it is not yet a clean arm64 source-tree rebuild.
- PBRP-only binaries from the 32-bit build are not copied into the arm64
  image because they cannot be used by the aarch64 userspace.
- The included flashable zip still carries the original Mystic tools payload,
  but the working Tools page does not depend on it.
- Encryption and FBE behaviour follow the known-good TWRP base and have not
  been modified by this repository.

## Legal

PBRP, TWRP and the Android build system are distributed under their respective
open-source licenses. This repository keeps those notices intact. You are
responsible for complying with the licenses of every component you build and
redistribute, and for any warranty, bootloader-unlock or data-loss consequences
of flashing experimental software.
