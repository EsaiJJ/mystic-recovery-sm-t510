# MysticRecovery for Samsung Galaxy Tab A 10.1 (SM-T510 / gta3xlwifi)

MysticRecovery is a PitchBlack/Mystic-themed recovery for the Samsung Galaxy
Tab A 10.1" 2019 Wi-Fi tablet (SM-T510, `gta3xlwifi`, Exynos 7904).

This repository contains the device configuration, branding automation,
packaging logic, and an **arm64 image rebuild script**. The arm64 image is
assembled from the proven TWRP 3.7.1_12 ARM64 kernel/DTBO/ramdisk and the
PitchBlack/Mystic theme resources, which avoids the broken 32-bit userspace
produced by the standalone PBRP source build.

## Status

- Supported image: `dist/MysticRecovery-gta3xlwifi-arm64-1.0.img` and its Odin
  tar/tar.md5 package.
- The arm64 image has been structurally verified: aarch64 recovery binary,
  matching kernel and DTBO, `exynos7904` hardware name, platform-specific
  fstab, MysticRecovery theme and branding, and size under the 45 MiB recovery
  partition.
- The old `Mystic-Recovery-gta3xlwifi-1.0.*` artifacts are legacy 32-bit
  PBRP/Mystic builds. Do not flash them on this tablet.
- The direct PBRP source build (`./build_mystic.sh all`) remains experimental
  and is not the supported image path.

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

```bash
export MYSTIC_SRC="$HOME/mystic-src"
export MYSTIC_GOOD_TWRP="$HOME/Downloads/sm t510/twrp-3.7.1_12-gta3xlwifi-arm64-20261128.img"
export MYSTIC_THEME_IMAGE="dist/Mystic-Recovery-gta3xlwifi-1.0.img"

./build_mystic.sh arm64
```

The script does not run `repo sync` and does not rebuild the PBRP userspace.
It:

1. extracts the known-good kernel, DTBO and ramdisk;
2. keeps the proven `exynos7904` init rc, fstab, vendor services and ARM64
   binaries;
3. installs the full PitchBlack/Mystic `twres` layout, removes the flashlight,
   OTA and Themes controls that the stock TWRP 3.7.1 engine cannot implement,
   rewrites every visible `TWRP`/`TeamWin`/`PitchBlack`/`PBRP` string to
   **MysticRecovery**, regenerates all splash/logo/lock/button art with the
   Mystic branding (no "Project" subtitle or third-party credit), sets the
   displayed version to `0.1.0`, and shows SM-T510 device info plus
   `EsaiJJ (MysticHero)` as the core contributor;
4. rebuilds the boot image with the original header values and appends the
   `SEANDROIDENFORCE` trailer;
5. packages an Odin tar/tar.md5, a flashable zip and `dist/SHA256SUMS.arm64`.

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
gta3xlwifi TWRP device tree uses `TARGET_ARCH := arm`. kernel/DTBO fixes alone
do not change that.

## Flashing

1. Back up anything important.
2. Boot the tablet into Download Mode: power off, then hold **Volume Up +
   Volume Down** while connecting USB.
3. In Odin, put this file in **AP**:
   `dist/MysticRecovery-gta3xlwifi-arm64-1.0.tar`
4. Leave **Re-Partition** unchecked.
5. Flash, then boot directly to recovery with **Power + Volume Up**.
6. Optional: sideload
   `dist/MysticRecovery-gta3xlwifi-arm64-1.0-flashable.zip` to install the
   Mystic tools payload.

Do not flash the legacy 32-bit `Mystic-Recovery-gta3xlwifi-1.0.tar`.

A recovery-only flash cannot fix an Android bootloop caused by `boot`,
`system` or `vendor`. If Android still bootloops after a correct recovery-only
flash, reflash the matching AP/boot or full ROM.

## Branding details

- Visible name: **MysticRecovery**.
- Accent: **`#7C4DFF`**.
- User data path for themes, fonts and tools: **`/sdcard/Mystic`**.
- Flashable ZIP prefix: **`Mystic-`**.
- Internal `PB_*`, `pbrp` make targets and `ro.pb.*` identifiers are preserved
  so the PBRP engine keeps working.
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
device/samsung/gta3xlwifi/              BoardConfig, product, fstab, mkbootimg
local_manifests/mystic.xml              base gta3xlwifi tree
scripts/mystic-rebrand.sh               branding wrapper
scripts/mystic_rebrand.py               safe text/XML rebrand worker
scripts/mystic_assets.py                Pillow splash/logo/button generator
.github/workflows/build-mystic.yml      lint + self-hosted build workflow
```

## Known limitations

- The arm64 image reuses the kernel, DTBO and recovery engine from the known-good
  TWRP release; it is not yet a clean arm64 source-tree rebuild.
- PBRP-only binaries from the 32-bit build are not copied into the arm64
  image because they cannot be used by the aarch64 userspace.
- The included flashable zip reuses the existing Mystic tools payload; its
  `magiskboot` helper is retained from the original package.
- Encryption and FBE behaviour follow the known-good TWRP base and have not
  been modified by this repository.
- The direct PBRP source build remains unvalidated on hardware.

## Legal

PBRP, TWRP and the Android build system are distributed under their respective
open-source licenses. This repository keeps those notices intact. You are
responsible for complying with the licenses of every component you build and
redistribute, and for any warranty, bootloader-unlock or data-loss consequences
of flashing experimental software.
