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


def scrub(text):
    # Visible branding only. Translation keys such as `twrp_header` and
    # `pbrp_special_btn` must stay untouched or the engine reports missing
    # string resources and falls back to unbranded defaults.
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


def scrub_text_payload(text):
    # Protect {@key=visible default} tokens so only the default gets rebranded.
    tokens = []

    def stash(match):
        tokens.append('{@' + match.group(1) + '=' + scrub(match.group(2)) + '}')
        return '\x00%d\x00' % (len(tokens) - 1)

    out = re.sub(r'\{@([^=}]+)=([^}]*)\}', stash, text)
    out = scrub(out)
    for index, token in enumerate(tokens):
        out = out.replace('\x00%d\x00' % index, token)
    return out


def drop_button_with(xml_text, needle):
    return re.sub(
        r'<button\b[^>]*>.*?</button>',
        lambda m: '' if needle in m.group(0) else m.group(0),
        xml_text, flags=re.S)


def toggle_status(x, y, variable, label):
    """ON/OFF labels; an unset variable means standard ADB is already on."""
    lines = []
    for op, color, text in (
            ('!=', '#00FF66', 'ON'), ('=', '#FF6B6B', 'OFF')):
        lines.extend([
            '\t\t\t<text color="%s">' % color,
            '\t\t\t\t<condition var1="%s" op="%s" var2="0"/>' %
            (variable, op),
            '\t\t\t\t<font resource="font_s"/>',
            '\t\t\t\t<placement x="%d" y="%d"/>' % (x, y),
            '\t\t\t\t<text>%s: %s</text>' % (label, text),
            '\t\t\t</text>',
        ])
    return lines


def restyle_button_containing(xml_text, needle, style, x, y):
    pattern = (r'<button\b[^>]*>(?:(?!</button>).)*?' + re.escape(needle) +
               r'(?:(?!</button>).)*?</button>')

    def repl(match):
        block = match.group(0)
        block = re.sub(r'<button\b[^>]*>',
                       '<button style="%s">' % style, block, count=1)
        block = re.sub(r'<placement\b[^>]*/>',
                       '<placement x="%s" y="%s"/>' % (x, y), block, count=1)
        return block

    return re.sub(pattern, repl, xml_text, flags=re.S)


about_values = {
    'device_name': 'Device: SM-T510',
    'device_codename': 'Codename: gta3xlwifi',
    'pb_version': 'Version: 0.1.0',
    'build_date': 'Build: 2026-11-28',
    'device_maintainer1': 'Maintainer: EsaiJJ (MysticHero)',
}

for xml in root.rglob('*.xml'):
    s = xml.read_text(errors='replace')

    # Remove hardware-key wrappers and every flashlight/torch binding. The
    # stock TWRP 3.7.1 engine has no flashlight action, and the volume-up
    # binding fires during startup and restarts recovery in a loop.
    s = re.sub(
        r'<action>\s*<touch hkey="power"\s*/>\s*'
        r'<action function="overlay">reboot_secondary</action>\s*</action>',
        '', s)
    s = re.sub(
        r'<action>(?:(?!</action>).)*?flashlight(?:(?!</action>).)*?</action>',
        '', s, flags=re.S)
    s = re.sub(r'<action function="flashlight"\s*/>', '', s)
    s = re.sub(r'<action>\s*<touch hkey="volup"[^>]*/>\s*</action>', '', s)
    s = drop_button_with(s, 'flashlight')

    # Splash screen: no "Project" subtitle and no third-party designer credit.
    if xml.name == 'splash.xml':
        s = re.sub(
            r'<text color="[^"]*">.*?<text>Project</text>.*?</text>',
            '', s, flags=re.S)
        s = re.sub(
            r'<text color="[^"]*">.*?Design by @AlexBesida.*?</text>\s*</text>',
            '', s, flags=re.S)
        s = s.replace(
            '<placement x="540" y="600" placement="4"/>',
            '<placement x="540" y="960" placement="4"/>')

    if xml.name == 'ui.xml':
        # The no-navbar template placed Console/Terminal over the last row of
        # home buttons. Drop the dead lightning control and move both to the
        # normal navbar line.
        template = re.search(
            r'(<template name="page_without_navbar">)(.*?)(</template>)', s, re.S)
        if template:
            block = template.group(2)
            block = drop_button_with(block, '<icon resource="flash"/>')
            block = block.replace('y="%row24_y%"', 'y="%navbar_btn_y%"')
            s = (s[:template.start(2)] + block + s[template.end(2):])

        # Show the battery percentage beside the Celsius reading instead of
        # stranding it at the far right of the status bar.
        s = s.replace(
            '<placement x="%indent_right%" y="%row1_header_y%" placement="1"/>',
            '<placement x="330" y="%row1_header_y%"/>')

        # Put a compact brightness slider in the same top status row, just to
        # the right of the battery/Celsius readout. It uses TWRP's persisted
        # brightness percentage and applies the value while dragging.
        status_slider = (
            '\n\t\t\t<slidervalue>'
            '\n\t\t\t\t<condition var1="tw_has_brightnesss_file" var2="1"/>'
            '\n\t\t\t\t<placement x="400" y="12" w="170"/>'
            '\n\t\t\t\t<colors line="#FFFFFF80" slider="#7C4DFF"/>'
            '\n\t\t\t\t<dimensions lineh="4" linepadding="0" sliderw="6" sliderh="24"/>'
            '\n\t\t\t\t<data variable="tw_brightness_pct" min="1" max="100"'
            ' showcurr="0" changeondrag="1"/>'
            '\n\t\t\t\t<actions>'
            '\n\t\t\t\t\t<action function="set">tw_brightness=%tw_brightness_max%</action>'
            '\n\t\t\t\t\t<action function="compute">tw_brightness*%tw_brightness_pct%</action>'
            '\n\t\t\t\t\t<action function="compute">tw_brightness/100</action>'
            '\n\t\t\t\t\t<action function="setbrightness">%tw_brightness%</action>'
            '\n\t\t\t\t</actions>'
            '\n\t\t\t</slidervalue>')
        battery_re = re.compile(
            r'(<text color="%text_color%">\s*<conditions>\s*'
            r'<condition var1="tw_no_battery_percent" var2="0"/>\s*'
            r'<condition var1="tw_battery" op="&gt;" var2="0"/>\s*'
            r'<condition var1="tw_battery" op="&lt;" var2="101"/>\s*'
            r'</conditions>\s*<font resource="font_m"/>\s*'
            r'<placement x="330" y="%row1_header_y%"/>\s*'
            r'<text>%tw_battery%</text>\s*</text>)', re.S)
        s, slider_count = battery_re.subn(
            lambda match: match.group(1) + status_slider, s)
        print('[arm64] top brightness sliders: %d' % slider_count)

        # Explorer options: the dialog x used a bare variable name, so it was
        # rendered at 0 and the cards/storage list hung off the right edge.
        s = s.replace('x="row_filter_dialog"', 'x="%row_filter_dialog%"')

        # Dedicated full-size Image/Zips buttons for the Install screens.
        s = s.replace(
            '<image name="filter" filename="install_filter_FAB" retainaspect="1"/>',
            '<image name="filter" filename="install_filter_FAB" retainaspect="1"/>\n'
            '\t\t<image name="mode_img" filename="mystic_img_fab" retainaspect="1"/>\n'
            '\t\t<image name="mode_zip" filename="mystic_zip_fab" retainaspect="1"/>\n'
            '\t\t<image name="mystic_reboot_button" '
            'filename="mystic_reboot_button" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_adb" filename="mystic_tool_adb" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_fastboot" filename="mystic_tool_fastboot" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_permissions" filename="mystic_tool_permissions" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_mount" filename="mystic_tool_mount" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_brightness" filename="mystic_tool_brightness" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_download" filename="mystic_tool_download" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_usb" filename="mystic_tool_usb" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_unmount" filename="mystic_tool_unmount" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_usboff" filename="mystic_tool_usboff" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_screenoff" filename="mystic_tool_screenoff" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_screenon" filename="mystic_tool_screenon" retainaspect="1"/>\n'
            '\t\t<image name="mystic_tool_settings" filename="mystic_tool_settings" retainaspect="1"/>')

    if xml.name == 'portrait.xml':
        # Lock screen: keep only the Mystic logo, remove the second overlapping
        # graphic and the leftover torch/lightning buttons.
        s = re.sub(
            r'<image>\s*<image resource="lock_screen_gfx"/>.*?</image>',
            '', s, flags=re.S)
        s = drop_button_with(s, 'button_torch')

        # Settings: show ADB/Fastboot state directly under the header so a
        # wrong toggle is obvious before changing anything else.
        settings_anchor = (
            '\t\t\t<text style="text_sub_header">\n'
            '\t\t\t\t<placement x="%col1_x_header%" y="%row4_header_y%"/>\n'
            '\t\t\t\t<text>{@settings_gen_hdr=General Settings}</text>\n'
            '\t\t\t</text>\n')
        if settings_anchor in s:
            s = s.replace(
                settings_anchor,
                settings_anchor + '\n'.join(
                    toggle_status(90, 250, 'tw_enable_adb', 'ADB') +
                    toggle_status(560, 250, 'tw_enable_fastboot',
                                  'Fastboot')) + '\n',
                1)
            print('[arm64] settings state indicators added')

        # Reboot page: remove the donation line and replace the cramped 533px
        # buttons with a narrower, evenly spaced two-column grid.
        old_style = (
            '\t\t<style name="main_button_half_height_new">\n'
            '\t\t\t<highlight color="%highlight_color%"/>\n'
            '\t\t\t<font resource="font_card" color="%text_main_button_color%"/>\n'
            '\t\t\t<image resource="main_button_half_height_new"/>\n'
            '\t\t</style>')
        if old_style in s:
            s = s.replace(old_style, old_style + '\n\n'
                '\t\t<style name="mystic_reboot_button">\n'
                '\t\t\t<highlight color="%highlight_color%"/>\n'
                '\t\t\t<font resource="font_card" color="%text_main_button_color%"/>\n'
                '\t\t\t<image resource="mystic_reboot_button"/>\n'
                '\t\t</style>')

        reboot = re.search(r'(<page name="reboot">)(.*?)(</page>)', s, re.S)
        if reboot:
            block = reboot.group(2)
            block = re.sub(
                r'\s*<text style="text_sub_header">\s*'
                r'<placement x="%reboot_text_sub_header_x_300%" y="%row8_y%"/>\s*'
                r'<text>\{@pb_donate=[^<]*</text>\s*</text>',
                '', block, count=1)
            block = block.replace(
                '<condition var1="tw_download_mode" var2="1"/>\n'
                '\t\t\t\t<text>{@rb_download_btn=Download}</text>\n'
                '\t\t\t\t<placement x="%reboot_main_button_half_height_new_x_520%" y="%row16_y%"/>',
                '<condition var1="tw_download_mode" var2="1"/>\n'
                '\t\t\t\t<text>{@rb_download_btn=Download}</text>\n'
                '\t\t\t\t<placement x="550" y="1040">\n'
                '\t\t\t\t\t<conditions>\n'
                '\t\t\t\t\t\t<condition var1="tw_reboot_bootloader" var2="0"/>\n'
                '\t\t\t\t\t</conditions>\n'
                '\t\t\t\t</placement>\n'
                '\t\t\t\t<placement x="550" y="1280">\n'
                '\t\t\t\t\t<conditions>\n'
                '\t\t\t\t\t\t<condition var1="tw_reboot_bootloader" var2="1"/>\n'
                '\t\t\t\t\t</conditions>\n'
                '\t\t\t\t</placement>')
            block = block.replace('style="main_button_half_height_new"',
                                  'style="mystic_reboot_button"')
            block = block.replace(
                'x="%reboot_main_button_half_height_new_x_20%"', 'x="30"')
            block = block.replace(
                'x="%reboot_main_button_half_height_new_x_520%"', 'x="550"')
            block = block.replace('y="%row10_y%"', 'y="800"')
            block = block.replace('y="%row13_y%"', 'y="1040"')
            block = block.replace('y="%row16_y%"', 'y="1280"')
            block = block.replace('y="%row19_y%"', 'y="1520"')
            s = s[:reboot.start(2)] + block + s[reboot.end(2):]

        # Built-in tool pages should return to the screen that opened them,
        # not always to Advanced.
        for page_name in ('copylog', 'sideload'):
            s = s.replace(
                '<action function="page">%s</action>' % page_name,
                '<action function="set">tw_back=advanced</action>\n'
                '\t\t\t\t\t<action function="page">%s</action>' % page_name,
                1)
        fm_item = re.search(
            r'(<listitem name="\{@file_manager_btn=File Manager\}">.*?'
            r'</listitem>)', s, re.S)
        if fm_item:
            block = fm_item.group(1)
            block = block.replace(
                '<action function="page">filemanagerlist</action>',
                '<action function="set">tw_back=advanced</action>\n'
                '\t\t\t\t\t<action function="page">filemanagerlist</action>')
            s = s[:fm_item.start(1)] + block + s[fm_item.end(1):]

        for page_name in ('copylog', 'filemanagerlist', 'sideload'):
            page = re.search(r'(<page name="%s">)(.*?)(</page>)' % page_name,
                             s, re.S)
            if not page:
                continue
            block = page.group(2)
            block = block.replace(
                '<action function="set">tw_back=advanced</action>', '')
            block = block.replace(
                '<action function="page">advanced</action>',
                '<action function="page">%tw_back%</action>')
            s = s[:page.start(2)] + block + s[page.end(2):]

        # The read-only slider text used the dark 45px style and crowded the
        # control. Use the smaller white font so the full label fits cleanly.
        s = s.replace(
            '\t\t\t<slider>\n'
            '\t\t\t\t<text>{@swipe_allow_mod=Swipe to Allow Modifications}</text>',
            '\t\t\t<slider>\n'
            '\t\t\t\t<font resource="font_m" color="#FFFFFF"/>\n'
            '\t\t\t\t<text>{@swipe_allow_mod=Swipe to Allow Modifications}</text>')

        # Never show the "Install MysticRecovery App" prompt after reboot.
        s = re.sub(
            r'<page name="appcheck">.*?</page>',
            '<page name="appcheck">\n'
            '\t\t\t<action>\n'
            '\t\t\t\t<action function="reboot">%tw_reboot_param%</action>\n'
            '\t\t\t</action>\n'
            '\t\t</page>',
            s, count=1, flags=re.S)
        s = re.sub(
            r'\n\s*<page name="rebootapp">.*?</page>', '', s,
            count=1, flags=re.S)

        # Advanced page had a "scroll down for more" notice with nothing below.
        s = re.sub(
            r'<image>\s*<image resource="scrolling_notice"/>.*?</image>',
            '', s, flags=re.S)

        # Explorer options storage list overflowed the dialog on the right and
        # bottom. Size it to the dialog now that the dialog is positioned
        # correctly.
        s = s.replace(
            '<placement x="%s_list_x%" y="%row12_y%" '
            'w="content_overlay_width" h="%partitionlist_storage_height%"/>',
            '<placement x="%s_list_x%" y="960" w="830" h="330"/>')
        s = s.replace(
            '<placement x="%s_list_x%" y="%filter_new_s_list_y%" '
            'w="content_overlay_width" h="%partitionlist_storage_height%"/>',
            '<placement x="%s_list_x%" y="960" w="830" h="330"/>')

        # TWRP 3.7.1 splits filter extensions on semicolons; the PBRP theme
        # used commas, which made every filtered file list appear empty.
        s = s.replace('extn=".zip,.ozip,.ZIP,.OZIP,.img,.IMG"',
                      'extn=".zip;.ozip;.ZIP;.OZIP;.img;.IMG"')

        # The bundled binary has no PBRP exten action. Remove the remaining
        # File Manager use so no tap can produce an unknown-action error.
        s = s.replace(
            '<action function="exten">%tw_filename1%</action>', '')

        # Split the Install file list into ZIP and IMG views. The switch is a
        # dedicated full-size floating button, not crammed into Explorer
        # options.
        install = re.search(r'(<page name="install">)(.*?)(</page>)', s, re.S)
        if install:
            original = install.group(0)
            zip_button = (
                '\n\t\t<button>\n'
                '\t\t\t<placement x="595" y="1500"/>\n'
                '\t\t\t<image resource="mode_img"/>\n'
                '\t\t\t<actions>\n'
                '\t\t\t\t<action function="set">pb_back=install_image</action>\n'
                '\t\t\t\t<action function="page">install_image</action>\n'
                '\t\t\t</actions>\n'
                '\t\t</button>\n')
            zips_button = (
                '\n\t\t<button>\n'
                '\t\t\t<placement x="595" y="1500"/>\n'
                '\t\t\t<image resource="mode_zip"/>\n'
                '\t\t\t<actions>\n'
                '\t\t\t\t<action function="set">pb_back=install</action>\n'
                '\t\t\t\t<action function="page">install</action>\n'
                '\t\t\t</actions>\n'
                '\t\t</button>\n')
            def make_selectable(block, image_mode=False):
                # The shipped TWRP binary does not implement PBRP's exten
                # action. Drop all extension-derived routing and install a
                # direct handler for this page's fixed file type.
                block = re.sub(
                    r'\n\s*<action>\s*<condition var1="tw_filename" op="modified"/>\s*'
                    r'<action function="exten">[^<]*</action>\s*</action>',
                    '', block, count=1, flags=re.S)
                block = re.sub(
                    r'\n\s*<action>\s*<conditions>\s*'
                    r'<condition var1="pb_file_extn"[^>]*/>\s*'
                    r'<condition var1="tw_filename" op="modified"/>\s*'
                    r'</conditions>\s*<actions>.*?</actions>\s*</action>',
                    '', block, flags=re.S)
                if image_mode:
                    handler = (
                        '\t\t\t<action>\n'
                        '\t\t\t\t<condition var1="tw_filename" op="modified"/>\n'
                        '\t\t\t\t<actions>\n'
                        '\t\t\t\t\t<action function="set">tw_is_slot_part=0</action>\n'
                        '\t\t\t\t\t<action function="page">flashimage_confirm</action>\n'
                        '\t\t\t\t</actions>\n'
                        '\t\t\t</action>\n')
                else:
                    handler = (
                        '\t\t\t<action>\n'
                        '\t\t\t\t<condition var1="tw_filename" op="modified"/>\n'
                        '\t\t\t\t<actions>\n'
                        '\t\t\t\t\t<action function="queuezip"/>\n'
                        '\t\t\t\t\t<action function="page">flash_confirm</action>\n'
                        '\t\t\t\t</actions>\n'
                        '\t\t\t</action>\n')
                anchor = '\t\t\t<action>\n\t\t\t\t<touch key="back"/>'
                return block.replace(anchor, handler + anchor, 1)

            zip_only = original.replace(
                '<filter extn=".zip;.ozip;.ZIP;.OZIP;.img;.IMG"',
                '<filter extn=".zip;.ozip;.ZIP;.OZIP"')
            zip_only = make_selectable(zip_only)
            zip_only = zip_only.replace('</page>', zip_button + '\t\t</page>')
            image_only = (original
                .replace('<page name="install">', '<page name="install_image">')
                .replace('<filter extn=".zip;.ozip;.ZIP;.OZIP;.img;.IMG"',
                         '<filter extn=".img;.IMG"')
                .replace('<text>{@install_zip_hdr=Install Package}</text>',
                         '<text>{@install_image_hdr=Install Image}</text>')
                .replace('pb_back=install', 'pb_back=install_image'))
            image_only = make_selectable(image_only, image_mode=True)
            image_only = image_only.replace(
                '</page>', zips_button + '\t\t</page>')
            s = (s[:install.start()] + zip_only + '\n\n' + image_only +
                 s[install.end():])

        # Home screen: replace the mixed-size controls with one clean
        # 2-column x 5-row grid of identical large buttons.
        main2 = re.search(r'(<page name="main2">)(.*?)(</page>)', s, re.S)
        if main2:
            home_buttons = [
                ('main_button_install', 'install_btn', 'Install', 'install',
                 ['<action function="queueclear"/>',
                  '<action function="set">tw_selectimage=0</action>'], None),
                ('main_button_wipe', 'wipe_btn', 'Wipe', 'wipe', [], None),
                ('main_button_backup', 'backup_btn', 'Backup', 'backup', [], None),
                ('main_button_restore', 'restore_btn', 'Restore', 'restore', [], None),
                ('main_button_mount', 'mount_btn', 'Mount', 'mount', [], None),
                ('main_button_advanced', 'advanced_btn', 'Advanced', 'advanced', [], None),
                ('main_button_settings', 'settings_btn', 'Settings',
                 'settings', [], 'main'),
                ('main_button_reboot', 'reboot_btn', 'Reboot', 'reboot', [], None),
                ('main_button_specials_info', 'about_pbrp', 'About', 'about', [], None),
                ('main_button_additional', 'tools1', 'Tools', 'tools', [], 'main2'),
            ]
            positions = [
                (39, 256), (558, 256),
                (39, 560), (558, 560),
                (39, 864), (558, 864),
                (39, 1168), (558, 1168),
                (39, 1472), (558, 1472),
            ]
            body = [
                '\t\t<template name="page_without_navbar"/>',
                '',
                '\t\t<text style="text_l">',
                '\t\t\t<placement x="%col1_x_header%" y="%row3_header_y%"/>',
                '\t\t\t<text>{@twrp_header=MysticRecovery}</text>',
                '\t\t</text>',
                '',
                '\t\t<text style="text_sub_header">',
                '\t\t\t<condition var1="tw_no_cpu_temp" var2="0"/>',
                '\t\t\t<placement x="%col1_x_header%" y="%row4_header_y%"/>',
                '\t\t\t<text>0.1.0</text>',
                '\t\t</text>',
                '',
                '\t\t<!-- Buttons -->',
            ]
            for (icon, key, label, page, extra, twback), (x, y) in zip(
                    home_buttons, positions):
                body.extend([
                    '\t\t<button style="main_button_black">',
                    '\t\t\t<placement x="%d" y="%d" textplacementmain="1"/>' % (x, y),
                    '\t\t\t<icon resource="%s"/>' % icon,
                    '\t\t\t<text>{@%s=%s}</text>' % (key, label),
                    '\t\t\t<actions>',
                ])
                if twback:
                    body.append(
                        '\t\t\t\t<action function="set">tw_back=%s</action>' % twback)
                body.extend('\t\t\t\t' + action for action in extra)
                body.extend([
                    '\t\t\t\t<action function="page">%s</action>' % page,
                    '\t\t\t</actions>',
                    '\t\t</button>',
                ])
            s = (s[:main2.start(2)] + '\n'.join(body) + '\n\t\t' +
                 s[main2.end(2):])

        # Tools cards: bigger background so the icon and label do not collide.
        s = re.sub(
            r'(<style name="main_button_tools">)(.*?)(</style>)',
            lambda m: (m.group(1) +
                       m.group(2).replace('main_button_tools',
                                          'main_button_half_height') +
                       m.group(3)),
            s, flags=re.S)

    if xml.name == 'extras.xml':
        s = re.sub(
            r'<page name="special_setting">.*?</page>', '', s, flags=re.S)
        s = re.sub(
            r'<page name="rename_c">.*?</page>', '', s, flags=re.S)

        def tool_button(x, y, icon, label, actions, conditions=None):
            lines = ['\t\t<button style="main_button_tools">']
            if conditions:
                lines.extend('\t\t\t' + condition for condition in conditions)
            lines.extend([
                '\t\t\t<placement x="%d" y="%d" textplacementmain="3"/>' %
                (x, y),
                '\t\t\t<icon resource="%s"/>' % icon,
                '\t\t\t<text>%s</text>' % label,
                '\t\t\t<actions>',
            ])
            lines.extend('\t\t\t\t' + action for action in actions)
            lines.extend(['\t\t\t</actions>', '\t\t</button>'])
            return '\n'.join(lines)

        def common_action(action, param, text1, text2, complete):
            return [
                '<action function="set">tw_back=tools</action>',
                '<action function="set">pb_reboot_recovery=0</action>',
                '<action function="set">tw_has_cancel=0</action>',
                '<action function="set">tw_has_action2=0</action>',
                '<action function="set">tw_action=%s</action>' % action,
                '<action function="set">tw_action_param=%s</action>' % param,
                '<action function="set">tw_action_text1=%s</action>' % text1,
                '<action function="set">tw_action_text2=%s</action>' % text2,
                '<action function="set">tw_complete_text1=%s</action>' %
                complete,
                '<action function="page">action_page</action>',
            ]

        def confirm_action(action, param, text1, text2, slider, complete):
            return [
                '<action function="set">tw_back=tools</action>',
                '<action function="set">pb_reboot_recovery=0</action>',
                '<action function="set">tw_has_cancel=0</action>',
                '<action function="set">tw_has_action2=0</action>',
                '<action function="set">tw_action=%s</action>' % action,
                '<action function="set">tw_action_param=%s</action>' % param,
                '<action function="set">tw_text1=%s</action>' % text1,
                '<action function="set">tw_text2=%s</action>' % text2,
                '<action function="set">tw_action_text1=%s</action>' % text1,
                '<action function="set">tw_action_text2=%s</action>' % text2,
                '<action function="set">tw_text4=</action>',
                '<action function="set">tw_slider_text=%s</action>' % slider,
                '<action function="set">tw_complete_text1=%s</action>' %
                complete,
                '<action function="page">confirm_action</action>',
            ]

        def back_to(actions, page):
            return [action.replace('tw_back=tools', 'tw_back=' + page)
                    for action in actions]

        def usb_toggle(x, y, variable, other, icon, enable_actions,
                       off_label, on_label):
            off = tool_button(x, y, icon, off_label,
                              enable_actions + [
                '<action function="set">%s=1</action>' % variable,
                '<action function="set">%s=0</action>' % other,
            ], ['<condition var1="%s" op="=" var2="0"/>' % variable])
            on = tool_button(x, y, icon, on_label, [
                '<action function="cmd">setprop sys.usb.config none</action>',
                '<action function="set">%s=0</action>' % variable,
                '<action function="set">%s=0</action>' % other,
            ], ['<condition var1="%s" op="!=" var2="0"/>' % variable])
            return off + '\n' + on

        tools_body = [
            '\t\t<template name="page_without_logo"/>',
            '',
            '\t\t<image>',
            '\t\t\t<image resource="main_button_black3"/>',
            '\t\t\t<placement x="%indent%" y="%upper_header%"/>',
            '\t\t</image>',
            '\t\t<image>',
            '\t\t\t<image resource="customizations_icon"/>',
            '\t\t\t<placement x="45" y="%row3_header_y%"/>',
            '\t\t</image>',
            '\t\t<text style="text_l">',
            '\t\t\t<placement x="%col1_x_header%" y="%row3abc_header_y%"/>',
            '\t\t\t<text>Tools</text>',
            '\t\t</text>',
            *toggle_status(32, 250, 'tw_enable_adb', 'ADB'),
            *toggle_status(560, 250, 'tw_enable_fastboot', 'Fastboot'),
            '',
            tool_button(32, 324, 'console', 'Terminal', [
                '<action function="set">tw_terminal_location=/</action>',
                '<action function="page">terminalcommand</action>',
            ]),
            tool_button(560, 324, 'folder', 'File Manager', [
                '<action function="set">tw_back=tools</action>',
                '<action function="page">filemanagerlist</action>',
            ]),
            tool_button(32, 484, 'mtp', 'ADB Sideload', [
                '<action function="set">tw_back=tools</action>',
                '<action function="set">pb_reboot_recovery=0</action>',
                '<action function="page">sideload</action>',
            ]),
            tool_button(560, 484, 'i_icon', 'Copy Logs', [
                '<action function="set">tw_back=tools</action>',
                '<action function="set">pb_reboot_recovery=0</action>',
                '<action function="page">copylog</action>',
            ]),
            tool_button(32, 644, 'screenshot_icon', 'Screenshot', [
                '<action function="screenshot"/>',
            ]),
            tool_button(560, 644, 'brush', 'Reload Theme', [
                '<action function="reload"/>',
            ]),
            tool_button(32, 804, 'main_button_advanced', 'Fix Contexts',
                        common_action(
                            'fixcontexts', '',
                            'Fix Contexts',
                            'Restoring contexts on mounted partitions...',
                            'Contexts Fixed')),
            tool_button(560, 804, 'main_button_reboot',
                        'Flash Current Recovery',
                        confirm_action(
                            'reflashtwrp', '',
                            'Flash current MysticRecovery?',
                            'This reflashes the recovery image currently '
                            'running.',
                            'Swipe to Flash Recovery',
                            'MysticRecovery Reflashed')),
            tool_button(32, 964, 'more_icon', 'Open Recovery Script',
                        common_action(
                            'openrecoveryscript', '',
                            'Open Recovery Script',
                            'Run /cache/recovery/openrecoveryscript',
                            'Recovery Script Finished')),
            tool_button(560, 964, 'fingerprint', 'Decrypt Data', [
                '<action function="set">tw_back=tools</action>',
                '<action function="page">decrypt</action>',
            ]),
            tool_button(296, 1124, 'main_button_specials_info',
                        'More Features', [
                '<action function="set">tw_back=tools</action>',
                '<action function="page">tools2</action>',
            ]),
            '',
            '\t\t<action>',
            '\t\t\t<touch key="power+voldown"/>',
            '\t\t\t<action function="screenshot"/>',
            '\t\t</action>',
            '\t\t<action>',
            '\t\t\t<touch key="home"/>',
            '\t\t\t<action function="page">main</action>',
            '\t\t</action>',
            '\t\t<action>',
            '\t\t\t<touch key="back"/>',
            '\t\t\t<action function="page">main</action>',
            '\t\t</action>',
        ]
        tools_page = ('<page name="tools">\n' + '\n'.join(tools_body) +
                      '\n\t\t</page>')

        download_actions = confirm_action(
            'reboot', 'download',
            'Reboot to Download Mode?',
            'The tablet will restart into Samsung Download Mode.',
            'Swipe to Reboot Download',
            'Rebooting to Download Mode')
        download_actions.insert(
            6, '<action function="set">tw_reboot_param=download</action>')

        brightness_condition = [
            '<condition var1="tw_has_brightnesss_file" var2="1"/>'
        ]

        tools2_body = [
            '\t\t<template name="page_without_logo"/>',
            '',
            '\t\t<image>',
            '\t\t\t<image resource="main_button_black3"/>',
            '\t\t\t<placement x="%indent%" y="%upper_header%"/>',
            '\t\t</image>',
            '\t\t<image>',
            '\t\t\t<image resource="main_button_specials_info"/>',
            '\t\t\t<placement x="45" y="%row3_header_y%"/>',
            '\t\t</image>',
            '\t\t<text style="text_l">',
            '\t\t\t<placement x="%col1_x_header%" y="%row3abc_header_y%"/>',
            '\t\t\t<text>More Features</text>',
            '\t\t</text>',
            *toggle_status(32, 250, 'tw_enable_adb', 'ADB'),
            *toggle_status(560, 250, 'tw_enable_fastboot', 'Fastboot'),
            '',
            usb_toggle(32, 324, 'tw_enable_adb', 'tw_enable_fastboot',
                       'mystic_tool_adb', [
                '<action function="cmd">setprop sys.usb.config mtp,adb</action>',
            ], 'Enable ADB', 'Disable ADB'),
            usb_toggle(560, 324, 'tw_enable_fastboot', 'tw_enable_adb',
                       'mystic_tool_fastboot', [
                '<action function="cmd">setprop sys.usb.config none</action>',
                '<action function="cmd">setprop sys.usb.config fastboot</action>',
            ], 'Enable Fastboot', 'Disable Fastboot'),
            tool_button(32, 484, 'mystic_tool_permissions',
                        'Fix Permissions',
                        back_to(common_action(
                            'fixpermissions', '',
                            'Fix Permissions',
                            'Fixing permissions and contexts...',
                            'Permissions Fixed'), 'tools2')),
            tool_button(560, 484, 'mystic_tool_settings',
                        'Reset Settings', [
                '<action function="restoredefaultsettings"/>',
            ]),
            tool_button(32, 644, 'mystic_tool_mount', 'Mount Data', [
                '<action function="mount">/data</action>',
            ]),
            tool_button(560, 644, 'mystic_tool_unmount', 'Unmount Data', [
                '<action function="unmount">/data</action>',
            ]),
            tool_button(32, 804, 'mystic_tool_mount', 'Mount System', [
                '<action function="mount">/system_root</action>',
            ]),
            tool_button(560, 804, 'mystic_tool_unmount', 'Unmount System', [
                '<action function="unmount">/system_root</action>',
            ]),
            tool_button(32, 964, 'mystic_tool_usb', 'USB Mount', [
                '<action function="mount">usb</action>',
            ]),
            tool_button(560, 964, 'mystic_tool_usboff', 'USB Unmount', [
                '<action function="unmount">usb</action>',
            ]),
            tool_button(32, 1124, 'mystic_tool_screenoff', 'Screen Off', [
                '<action function="togglebacklight"/>',
            ]),
            tool_button(560, 1124, 'mystic_tool_download',
                        'Reboot Download',
                        back_to(download_actions, 'tools2')),
            tool_button(32, 1284, 'mystic_tool_brightness',
                        'Max Brightness', [
                '<action function="set">tw_brightness_pct=100</action>',
                '<action function="set">tw_brightness=%tw_brightness_max%</action>',
                '<action function="setbrightness">%tw_brightness%</action>',
            ], brightness_condition),
            tool_button(560, 1284, 'mystic_tool_screenon',
                        'Keep Screen On', [
                '<action function="set">tw_screen_timeout_secs=0</action>',
            ]),
            '',
            '\t\t<action>',
            '\t\t\t<touch key="power+voldown"/>',
            '\t\t\t<action function="screenshot"/>',
            '\t\t</action>',
            '\t\t<action>',
            '\t\t\t<touch key="home"/>',
            '\t\t\t<action function="page">main</action>',
            '\t\t</action>',
            '\t\t<action>',
            '\t\t\t<touch key="back"/>',
            '\t\t\t<action function="page">tools</action>',
            '\t\t</action>',
        ]
        tools2_page = ('<page name="tools2">\n' + '\n'.join(tools2_body) +
                       '\n\t\t</page>')
        s = re.sub(r'\n\s*<page name="tools">.*?</page>',
                   lambda match: '\n' + tools_page + '\n\n' + tools2_page,
                   s, count=1, flags=re.S)

    # Remove the brush/Themes shortcut and the customizations page it opens.
    s = drop_button_with(s, 'page">customizations')
    if xml.name == 'extras.xml':
        s = re.sub(
            r'<page name="customizations">.*?</page>', '', s, flags=re.S)

    # Remove the decorative "Mystic Special / Customize / MysticRecovery!"
    # block and the mini info lines that render over the main buttons.
    # Stop at the following Settings button so no enclosing tag is left behind.
    s = re.sub(
        r'<!--specialdetails-->.*?(?=<button style="main_button_back">)',
        '', s, flags=re.S)
    s = re.sub(
        r"<!-- Button's Description-->.*?(?=</page>)", '', s, flags=re.S)

    # Remove PBRP-only OTA settings from Special Settings.
    ota_start = s.find('<text>{@SETTINGOTA=')
    if ota_start != -1:
        ota_end = s.find('pbrp.ml/docs/OTA</text>', ota_start)
        if ota_end != -1:
            ota_end += len('pbrp.ml/docs/OTA</text>')
            s = s[:ota_start] + s[ota_end:]

    # About page: static device info and the requested core contributors.
    if xml.name == 'extras.xml':
        s = s.replace('<condition var1="pb_info" var2="OFFICIAL"/>', '')
        for key, value in about_values.items():
            s = re.sub(
                r'<text>\{@%s=[^<]*</text>' % re.escape(key),
                '<text>%s</text>' % value, s)
        contributor_block = re.compile(
            r'<text>\s*<font resource="font_pb_tools"[^>]*/>\s*'
            r'<placement[^>]*/>\s*'
            r'<text>\{@core_contributors=[^<]*</text>\s*</text>'
            r'(?:\s*<text\b[^>]*>.*?</text>\s*</text>)+', re.S)
        replacement = (
            '<text>\n'
            '\t\t\t\t<font resource="font_pb_tools" color="%sub_header_color%"/>\n'
            '\t\t\t\t<placement x="350" y="%row15_y%"/>\n'
            '\t\t\t\t<text>{@core_contributors=Core Contributors}</text>\n'
            '\t\t\t</text>\n'
            '\t\t\t<text>\n'
            '\t\t\t\t<font resource="font_sub_header" color="%sub_header_color%"/>\n'
            '\t\t\t\t<placement x="%center_x%" y="%row16a_y%" placement="5"/>\n'
            '\t\t\t\t<text>EsaiJJ (MysticHero)</text>\n'
            '\t\t\t</text>\n')
        s = contributor_block.sub(replacement, s, count=1)

    # Language resources override the inline defaults, so fix those too.
    if 'languages' in xml.parts:
        for key, value in about_values.items():
            s = re.sub(
                r'(<string name="%s">).*?(</string>)' % re.escape(key),
                lambda m: m.group(1) + value + m.group(2), s)
        s = re.sub(
            r'(<string name="about_pbrp">).*?(</string>)',
            r'\1About\2', s)
        s = re.sub(
            r'(<string name="SETTING">).*?(</string>)',
            r'\1Settings\2', s)
        s = s.replace('<!--About Mystic-->', '<!--About-->')
        # No OTA feature exists in this TWRP-based build, so remove the
        # leftover OTA string resources from every translation.
        s = re.sub(
            r'[ \t]*<string name="[^"]*(?:ota)[^"]*">.*?</string>[ \t]*(?:\n|$)',
            '', s, flags=re.I | re.M)
        s = re.sub(
            r'[ \t]*<string name="[^"]*">[^<]*OTA[^<]*</string>[ \t]*(?:\n|$)',
            '', s, flags=re.I | re.M)

    # Visible strings and version display. Only rewrite innermost <text>,
    # <string> and <description> payloads: action/page/variable values are also
    # plain text nodes and must not be renamed.
    for tag in ('text', 'string', 'description'):
        s = re.sub(
            r'(<%s\b[^>]*>)([^<]*)(</%s>)' % (tag, tag),
            lambda m: m.group(1) + scrub_text_payload(m.group(2)) + m.group(3), s)
    s = re.sub(r'\{@([^=}]+)=([^}]*)\}',
               lambda m: '{@' + m.group(1) + '=' + scrub(m.group(2)) + '}', s)
    s = s.replace('Mystic-%tw_version%', '0.1.0')
    s = s.replace('{@about_pbrp=About Mystic}', '{@about_pbrp=About}')
    s = s.replace('<text>About Mystic</text>', '<text>About</text>')
    s = re.sub(r'<title>.*?</title>', '<title>MysticRecovery</title>', s, flags=re.S)
    s = re.sub(r'<author>.*?</author>', '<author>Mystic</author>', s, flags=re.S)
    s = s.replace('#0090CA30', '#7C4DFF30').replace('#0090CA', '#7C4DFF')

    # PBRP's English language file omitted two backup summary strings that
    # TWRP reports as missing, and had two malformed closing tags.
    if xml.name == 'en.xml':
        s = s.replace('</strings>', '</string>')
        if '<string name="total_partitions_backup">' not in s:
            s = s.replace(
                '\t</resources>',
                '\t\t<string name="total_partitions_backup">'
                ' * Total number of partitions to back up: {1}</string>\n'
                '\t\t<string name="total_backup_size">'
                ' * Total size of all data: {1}MB</string>\n'
                '\t</resources>')

    xml.write_text(s)

sys.path.insert(0, str(scripts))
import mystic_assets as assets
images = root / 'images'
assets.write_if_changed(images / 'logo.png', assets.make_mark(128), False)
assets.write_if_changed(images / 'pb.png', assets.make_mark(128), False)
assets.write_if_changed(images / 'about.png', assets.make_mark(119), False)
assets.write_if_changed(images / 'splashlogo.png', assets.make_splash(719), False)
assets.write_if_changed(images / 'splashteamwin.png', assets.make_splash(719), False)
assets.write_if_changed(images / 'power_logo.png', assets.make_power_logo(940, 377), False)
assets.write_if_changed(images / 'lock_screen_gfx.png', assets.make_lock(997, 633), False)
assets.write_if_changed(images / 'slider_touch.png', assets.make_slider_touch(), False)
assets.write_if_changed(images / 'mystic_img_fab.png', assets.make_mode_fab('IMG'), False)
assets.write_if_changed(images / 'mystic_zip_fab.png', assets.make_mode_fab('ZIP'), False)
assets.write_if_changed(images / 'mystic_reboot_button.png', assets.make_reboot_button(), False)
tool_icons = {
    'mystic_tool_adb.png': 'adb',
    'mystic_tool_fastboot.png': 'fastboot',
    'mystic_tool_permissions.png': 'permissions',
    'mystic_tool_mount.png': 'mount',
    'mystic_tool_brightness.png': 'brightness',
    'mystic_tool_download.png': 'download',
    'mystic_tool_usb.png': 'usb',
    'mystic_tool_unmount.png': 'unmount',
    'mystic_tool_usboff.png': 'usboff',
    'mystic_tool_screenoff.png': 'screenoff',
    'mystic_tool_screenon.png': 'screenon',
    'mystic_tool_settings.png': 'settings',
}
for name, kind in tool_icons.items():
    assets.write_if_changed(images / name, assets.make_tool_icon(kind), False)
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
ro.mystic.version=0.1.0
ro.modversion=MysticRecovery-0.1.0-arm64-20261128-gta3xlwifi
ro.pb.version=0.1.0-arm64-20261128-gta3xlwifi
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
