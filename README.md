# MysticRecovery for Samsung Galaxy Tab A 10.1 (SM-T510 / gta3xlwifi)

MysticRecovery is a PitchBlack/Mystic-themed recovery for the Samsung Galaxy
Tab A 10.1" 2019 Wi-Fi tablet (SM-T510, `gta3xlwifi`, Exynos 7904).

This repository contains the device configuration, branding automation,
packaging logic, and an **arm64 image rebuild script**. The supported image is
assembled from the proven TWRP `3.7.1_12` ARM64 kernel, DTBO, ramdisk and
userspace, then overlaid with the full PitchBlack/Mystic `twres` theme. This
avoids the broken 32-bit userspace produced by the standalone PBRP source
build.

## Status

**First working recovery: hardware-verified on SM-T510.**

- Supported image: `dist/MysticRecovery-gta3xlwifi-arm64-1.0.img` and its Odin
  `tar`/`tar.md5` package.
- Verified after flashing on the tablet:
  - boots directly to recovery and stays there (restart count `1`, no loop);
  - `ro.twrp.version=3.7.1_12` (internal engine version, intentional);
  - `ro.mystic.brand=MysticRecovery`;
  - `ro.mystic.version=0.1.0` (version shown in the UI);
  - no parser, string-resource, unknown-action or `E:` errors in
    `/tmp/recovery.log`;
  - byte-accurate readback hash matches the built image;
  - the ROM ZIP in `/sdcard/MysticRecovery/` is untouched.
- The old `Mystic-Recovery-gta3xlwifi-1.0.*` artifacts are legacy 32-bit
  PBRP/Mystic builds. Do not flash them on this tablet.
- The direct PBRP source build (`./build_mystic.sh all`) remains experimental
  and is not the supported image path.

Current verified SHA256 values are recorded in `dist/SHA256SUMS.arm64`:

```text
61a43d3d5831196ed05ccbbc10fd0c16eaa1f421d0f9f57d8b65feaf1155b11d  MysticRecovery-gta3xlwifi-arm64-1.0.img
1ddceba911197b9f9e9286a88ed856d273a2e7d423385fff6e3ebb6743df0770  MysticRecovery-gta3xlwifi-arm64-1.0.tar
8bf07cbe6ed5a5c8e6c68e6b503e6e8438a04683f0a6c6ae4d7875d92ceb86e9  MysticRecovery-gta3xlwifi-arm64-1.0.tar.md5
076581943de3a5fed11e24a2ada009c6620428cd27cfc0f90590c6aba1adafef  MysticRecovery-gta3xlwifi-arm64-1.0-flashable.zip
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

For the arm64 rebuild:

- Linux host with `python3`, `cpio`, `xz`, `zip`, `tar`, `md5sum`, `sha256sum`.
- The known-good ARM64 TWRP image for this tablet.
- The Mystic/PBRP image that carries the desired theme resources.
- A source tree with `system/tools/mkbootimg/mkbootimg.py` (the PBRP tree from
  `./build_mystic.sh sync` is sufficient; no rebuild or sync is required).

For the legacy full source build:

- Ubuntu 22.04/24.04-compatible host, 100 GiB free disk, 16 GiB RAM, Java 11,
  `repo`, and the normal AOSP build packages.

The helper can install the full build dependencies:

```bash
./build_mystic.sh install-deps
```

## Building the supported arm64 image

`repo sync` is **not** run and the PBRP userspace is **not** rebuilt.

```bash
export MYSTIC_SRC="$HOME/mystic-src"
export JOBS=8

./build_mystic_arm64.sh
# or: JOBS=8 ./build_mystic.sh arm64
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

## Legacy source build

The original PBRP source path is retained for experimentation only:

```bash
export MYSTIC_SRC=/srv/android/mystic-pbrp
export JOBS=16

./build_mystic.sh sync
./build_mystic.sh brand
./build_mystic.sh build
./build_mystic.sh package
```

Modes:

- `sync`: `repo init`/`repo sync` of PBRP `android-12.1`, plus the gta3xlwifi
  tree and this repository's overlay.
- `brand`: rewrites visible PBRP strings, accent colour and asset paths.
- `build`: `lunch mystic_gta3xlwifi-eng`, then `mka recoveryimage` and
  `mka pbrp`.
- `package`: creates the legacy dist artifacts and `dist/SHA256SUMS`.

This path still produces a 32-bit ARM userspace because the available
gta3xlwifi TWRP device tree uses `TARGET_ARCH := arm`. Kernel/DTBO fixes alone
do not change that.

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
- Internal `PB_*`, `pbrp` make targets and `ro.pb.*` identifiers are preserved
  so the legacy PBRP build path keeps working.
- Copyright and license lines are preserved.

Check branding on a synchronized tree:

```bash
./scripts/mystic-rebrand.sh --root "$MYSTIC_SRC" --dry-run
./scripts/mystic-rebrand.sh --root "$MYSTIC_SRC" --check
```

## Repository layout

```text
build_mystic.sh                         build/sync/brand/package wrapper
build_mystic_arm64.sh                   supported arm64 image rebuild script
local_manifests/mystic.xml              base gta3xlwifi tree
scripts/mystic-rebrand.sh               branding wrapper
scripts/mystic_rebrand.py               safe text/XML rebrand worker
scripts/mystic_assets.py                Pillow splash/logo/button generator
.github/workflows/build-mystic.yml      lint + self-hosted build workflow
```

The GitHub workflow currently runs shell/Python lint checks on GitHub-hosted
runners and the legacy source build on the self-hosted AOSP runner. Use
`./build_mystic_arm64.sh` for the supported hardware-verified artifacts.

## Known limitations

- The arm64 image reuses the kernel, DTBO and recovery engine from the known-good
  TWRP release; it is not yet a clean arm64 source-tree rebuild.
- PBRP-only binaries from the 32-bit build are not copied into the arm64
  image because they cannot be used by the aarch64 userspace.
- The included flashable zip still carries the original Mystic tools payload,
  but the working Tools page does not depend on it.
- Encryption and FBE behaviour follow the known-good TWRP base and have not
  been modified by this repository.
- The direct PBRP source build remains unvalidated on hardware.

## Legal

PBRP, TWRP and the Android build system are distributed under their respective
open-source licenses. This repository keeps those notices intact. You are
responsible for complying with the licenses of every component you build and
redistribute, and for any warranty, bootloader-unlock or data-loss consequences
of flashing experimental software.
