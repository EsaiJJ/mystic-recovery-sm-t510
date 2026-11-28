#!/usr/bin/env bash
# Build a working MysticRecovery image for SM-T510 using the proven arm64
# TWRP 3.7.1_12 base and the PitchBlack/Mystic resources from the local build.
#
# This does not run `repo sync`. It rebuilds the recovery image from:
#   - known-good arm64 TWRP kernel, DTBO, ramdisk and device configuration
#   - PitchBlack/Mystic twres theme and charger resources from a built image
#
# Typical use:
#   ./build_mystic_arm64.sh
#
# Overrides:
#   MYSTIC_GOOD_TWRP   path to the known-good arm64 TWRP image
#   MYSTIC_THEME_IMAGE path to the old Mystic/PBRP image carrying the theme
#   MYSTIC_SRC         source tree containing system/tools/mkbootimg/mkbootimg.py
#   MYSTIC_ARM64_WORK  temporary work directory

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST="$ROOT/dist"
SRC="${MYSTIC_SRC:-$HOME/mystic-src}"
GOOD_TWRP="${MYSTIC_GOOD_TWRP:-/home/mystichero/Downloads/sm t510/twrp-3.7.1_12-gta3xlwifi-arm64-20261128.img}"
THEME_IMAGE="${MYSTIC_THEME_IMAGE:-$DIST/Mystic-Recovery-gta3xlwifi-1.0.img}"
MKBOOTIMG="${MKBOOTIMG:-$SRC/system/tools/mkbootimg/mkbootimg.py}"
WORK="${MYSTIC_ARM64_WORK:-/tmp/mystic-arm64-recovery}"
BASE="MysticRecovery-gta3xlwifi-arm64-1.0"
RECOVERY_LIMIT=$((0x02D00000))

die() { echo "ERROR: $*" >&2; exit 1; }
log() { echo "[arm64] $*"; }

[[ -f "$GOOD_TWRP" ]] || die "known-good TWRP image not found: $GOOD_TWRP"
[[ -f "$THEME_IMAGE" ]] || die "Mystic/PBRP theme image not found: $THEME_IMAGE"
[[ -f "$MKBOOTIMG" ]] || die "mkbootimg.py not found: $MKBOOTIMG"
command -v cpio >/dev/null || die "cpio is required"
command -v xz >/dev/null || die "xz is required"
command -v zip >/dev/null || die "zip is required"

mkdir -p "$DIST" "$WORK"

extract_ramdisk() {
    local image="$1" output="$2"
    python3 - "$image" "$output" <<'PY'
from pathlib import Path
import struct, sys

src, dst = Path(sys.argv[1]), Path(sys.argv[2])
b = src.read_bytes()
if b[:8] != b'ANDROID!':
    raise SystemExit(f'not an Android boot image: {src}')
ksz = int.from_bytes(b[8:12], 'little')
rsz = int.from_bytes(b[16:20], 'little')
psz = int.from_bytes(b[36:40], 'little')
ro = psz + ((ksz + psz - 1) // psz) * psz
dst.write_bytes(b[ro:ro + rsz])
PY
}

unpack_ramdisk() {
    local archive="$1" outdir="$2"
    rm -rf "$outdir"
    mkdir -p "$outdir"
    case "$(head -c 6 "$archive" | od -An -tx1 | tr -d ' \n')" in
        1f8b*) gzip -dc "$archive" | (cd "$outdir" && cpio -idm --quiet) ;;
        fd377a585a00*) xz -dc "$archive" | (cd "$outdir" && cpio -idm --quiet) ;;
        *) die "unsupported ramdisk compression: $archive" ;;
    esac
}

log "extracting known-good arm64 base"
BASE_RAMDISK="$WORK/base-ramdisk.xz"
extract_ramdisk "$GOOD_TWRP" "$BASE_RAMDISK"
unpack_ramdisk "$BASE_RAMDISK" "$WORK/base"

python3 - "$GOOD_TWRP" "$WORK" <<'PY'
from pathlib import Path
import sys
b = Path(sys.argv[1]).read_bytes()
w = Path(sys.argv[2])
ksz = int.from_bytes(b[8:12], 'little')
rsz = int.from_bytes(b[16:20], 'little')
psz = int.from_bytes(b[36:40], 'little')
ro = psz + ((ksz + psz - 1) // psz) * psz
so = ro + ((rsz + psz - 1) // psz) * psz
(w / 'kernel').write_bytes(b[psz:psz + ksz])
(w / 'recovery_dtbo').write_bytes(b[so:len(b) - 16])
PY

log "extracting Mystic/PitchBlack resources"
THEME_RAMDISK="$WORK/theme-ramdisk"
extract_ramdisk "$THEME_IMAGE" "$THEME_RAMDISK"
unpack_ramdisk "$THEME_RAMDISK" "$WORK/theme"

log "staging arm64 ramdisk"
rm -rf "$WORK/stage"
cp -a "$WORK/base" "$WORK/stage"
rm -rf "$WORK/stage/base" "$WORK/stage/ramdisk.xz" "$WORK/stage/ramdisk.gz"

# Use the full PitchBlack/Mystic theme for the layout and features, but remove
# the two hardware-key bindings that the stock TWRP 3.7.1 engine mishandles:
# volume-up flashlight and the power-key reboot overlay. Those make recovery
# exit and restart in a loop during startup.
rm -rf "$WORK/stage/twres"
cp -a "$WORK/theme/twres" "$WORK/stage/twres"

python3 - "$WORK/stage/twres" "$ROOT/scripts" <<'PY'
from pathlib import Path
import re, shutil, sys

root = Path(sys.argv[1])
scripts = Path(sys.argv[2])

for xml in root.rglob('*.xml'):
    s = xml.read_text(errors='replace')
    s = re.sub(
        r'<action>\s*<touch hkey="volup"[^>]*/>\s*'
        r'<action function="flashlight"\s*/>\s*</action>',
        '', s)
    s = re.sub(
        r'<action>\s*<touch hkey="power"\s*/>\s*'
        r'<action function="overlay">reboot_secondary</action>\s*</action>',
        '', s)
    s = re.sub(r'<action function="flashlight"\s*/>', '', s)
    # Full visible rebrand: no TWRP, TeamWin or PitchBlack/PBRP strings.
    replacements = (
        ('Team Win Recovery Project', 'MysticRecovery'),
        ('PitchBlackRecoveryProject', 'MysticRecovery'),
        ('PitchBlack Recovery Project', 'MysticRecovery'),
        ('PitchBlack', 'MysticRecovery'),
        ('PBRP', 'MysticRecovery'),
        ('TeamWin', 'Mystic'),
        ('TWRP', 'MysticRecovery'),
    )
    for old, new in replacements:
        s = s.replace(old, new)

    def scrub(text):
        phrases = (
            (r'Team Win Recovery Project', 'MysticRecovery'),
            (r'Team Win Recovery', 'MysticRecovery'),
            (r'TeamWin', 'Mystic'),
            (r'PitchBlackRecoveryProject', 'MysticRecovery'),
            (r'PitchBlack Recovery Project', 'MysticRecovery'),
            (r'PitchBlack', 'MysticRecovery'),
            (r'PBRP', 'MysticRecovery'),
            (r'TWRP', 'MysticRecovery'),
            (r'twrp', 'MysticRecovery'),
        )
        for pattern, value in phrases:
            text = re.sub(pattern, value, text, flags=re.IGNORECASE)
        return text

    s = re.sub(r'>([^<>]+)<', lambda m: '>' + scrub(m.group(1)) + '<', s)
    s = re.sub(r'\{@([^=}]+)=([^}]*)\}',
               lambda m: '{@' + m.group(1) + '=' + scrub(m.group(2)) + '}', s)
    s = re.sub(r'<title>.*?</title>', '<title>MysticRecovery</title>', s, flags=re.S)
    s = re.sub(r'<author>.*?</author>', '<author>Mystic</author>', s, flags=re.S)
    s = s.replace('#0090CA30', '#7C4DFF30').replace('#0090CA', '#7C4DFF')
    xml.write_text(s)

sys.path.insert(0, str(scripts))
import mystic_assets as assets
images = root / 'images'
assets.write_if_changed(images / 'logo.png', assets.make_mark(128), False)
assets.write_if_changed(images / 'pb.png', assets.make_mark(128), False)
assets.write_if_changed(images / 'about.png', assets.make_mark(119), False)
assets.write_if_changed(images / 'splashlogo.png', assets.make_splash(719), False)
assets.write_if_changed(images / 'power_logo.png', assets.make_power_logo(940, 377), False)
if (images / 'splashlogo.png').exists():
    shutil.copyfile(images / 'splashlogo.png', images / 'splashteamwin.png')
cards = {
    'main_button_pbrp_about.png': 'ABOUT MYSTICRECOVERY',
    'main_button_pbrp_custom.png': 'CUSTOMIZE',
    'main_button_pbrp_tools.png': 'MYSTICRECOVERY TOOLS',
    'main_button_pbrp_special_settings.png': 'SPECIAL SETTINGS',
}
for name, label in cards.items():
    target = images / name
    if target.exists():
        assets.write_if_changed(target, assets.make_card(1080, 458, label), False)
PY

if [[ -d "$WORK/theme/res/images" ]]; then
    cp -af "$WORK/theme/res/images/." "$WORK/stage/res/images/"
fi
if [[ -f "$WORK/theme/system/etc/mke2fs.conf" ]]; then
    cp -af "$WORK/theme/system/etc/mke2fs.conf" "$WORK/stage/system/etc/mke2fs.conf"
fi

cat >> "$WORK/stage/prop.default" <<'EOF'

#
# MysticRecovery / PitchBlack branding (arm64 port)
#
ro.mystic.brand=MysticRecovery
ro.mystic.version=1.0
ro.modversion=Mystic-12-arm64-20261128-gta3xlwifi-MYSTIC
ro.pb.version=12-arm64-20261128-gta3xlwifi-MYSTIC
ro.pb.fingerprint=Mystic/12-arm64/gta3xlwifi/20261128:MysticRecovery
ro.build.display.id=MysticRecovery-gta3xlwifi-arm64-1.0 eng.mystichero test-keys
ro.build.description=MysticRecovery-gta3xlwifi-arm64-1.0 eng.mystichero test-keys
ro.product.system.brand=Mystic
ro.product.system.manufacturer=Mystic
ro.product.system.name=mystic_gta3xlwifi
ro.product.vendor.brand=Mystic
ro.product.vendor.manufacturer=Mystic
ro.product.vendor.name=mystic_gta3xlwifi
EOF

# Preserve the executable bits copied from the known-good base and theme.
# Blanket chmod here would strip +x from /system/bin/recovery, sh and init.

log "packing ramdisk"
(
    cd "$WORK/stage"
    find . -mindepth 1 -print0 | LC_ALL=C sort -z |
        cpio --null -o -H newc -R 0:0 --numeric-uid-gid |
        xz -9 --check=crc32 --format=xz -c > "$WORK/ramdisk.cpio.xz"
)

log "building boot image"
IMG="$WORK/$BASE.img"
python3 "$MKBOOTIMG" \
    --kernel "$WORK/kernel" \
    --ramdisk "$WORK/ramdisk.cpio.xz" \
    --recovery_dtbo "$WORK/recovery_dtbo" \
    --cmdline 'androidboot.hardware=exynos7904 androidboot.selinux=enforcing buildvariant=eng' \
    --base 0x10000000 \
    --kernel_offset 0x8000 \
    --ramdisk_offset 0x1000000 \
    --second_offset 0 \
    --tags_offset 0x100 \
    --os_version 14.0.0 \
    --os_patch_level 2026-10 \
    --board SRPSA25A005RU \
    --pagesize 2048 \
    --header_version 1 \
    -o "$IMG"
printf 'SEANDROIDENFORCE' >> "$IMG"

size="$(stat -c '%s' "$IMG")"
(( size <= RECOVERY_LIMIT )) || die "recovery image too large: $size > $RECOVERY_LIMIT"
log "image size: $size bytes"

log "verifying image"
python3 - "$IMG" <<'PY'
from pathlib import Path
import hashlib, struct, sys
b = Path(sys.argv[1]).read_bytes()
ksz = int.from_bytes(b[8:12], 'little')
rsz = int.from_bytes(b[16:20], 'little')
psz = int.from_bytes(b[36:40], 'little')
ro = psz + ((ksz + psz - 1) // psz) * psz
so = ro + ((rsz + psz - 1) // psz) * psz
assert b[:8] == b'ANDROID!'
assert b[64:576].split(b'\0')[0] == b'androidboot.hardware=exynos7904 androidboot.selinux=enforcing buildvariant=eng'
assert b[-16:] == b'SEANDROIDENFORCE'
print('  kernel sha256:', hashlib.sha256(b[psz:psz + ksz]).hexdigest())
print('  dtbo sha256:  ', hashlib.sha256(b[so:-16]).hexdigest())
PY

log "packaging Odin artifacts"
cp -f "$IMG" "$DIST/$BASE.img"
tmp="$(mktemp -d)"
cp -f "$IMG" "$tmp/recovery.img"
(
    cd "$tmp"
    tar -H ustar -cf "$DIST/$BASE.tar" recovery.img
)
rm -rf "$tmp"
cp -f "$DIST/$BASE.tar" "$DIST/$BASE.tar.md5"
(cd "$DIST" && md5sum "$BASE.tar" >> "$BASE.tar.md5")

template="$DIST/Mystic-Recovery-gta3xlwifi-1.0-flashable.zip"
flashable="$DIST/$BASE-flashable.zip"
if [[ -f "$template" ]]; then
    cp -f "$template" "$flashable"
    tmp="$(mktemp -d)"
    cp -f "$IMG" "$tmp/recovery.img"
    (cd "$tmp" && zip -q "$flashable" recovery.img)
    rm -rf "$tmp"
else
    echo "WARNING: flashable ZIP template not found; created image and Odin tar only" >&2
fi

(
    cd "$DIST"
    sha256sum "$BASE.img" "$BASE.tar" "$BASE.tar.md5" > SHA256SUMS.arm64
    [[ -f "$flashable" ]] && sha256sum "$BASE-flashable.zip" >> SHA256SUMS.arm64
)

log "done"
ls -lh "$DIST/$BASE.img" "$DIST/$BASE.tar" "$DIST/$BASE.tar.md5" "$DIST/SHA256SUMS.arm64"
[[ -f "$flashable" ]] && ls -lh "$flashable"
