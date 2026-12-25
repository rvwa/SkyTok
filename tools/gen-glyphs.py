#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
"""Writes src/UI/Components/CLDGlyphData.h: the menu's Material 3 icons (Material Symbols Rounded, Google, Apache 2.0).

    python3 -I tools/gen-glyphs.py [reference SettingsGlyph.java]

Outlines come from the installed variable font (filled, weight 400, optical size 24); the ones the reference draws itself
are read from its file, so they match it point for point. Coordinates are 24-unit, stored as uint16 = value * 2048.
"""
import re, sys, pathlib
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.basePen import decomposeQuadraticSegment

FONT = '/usr/share/fonts/TTF/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf'
ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'src/UI/Components/CLDGlyphData.h'

# the menu's names (SF Symbols) -> Material Symbols. A name without «.fill» maps to the same filled picture: the reference
# fills all of them. A leading «=» asks for the outlined one.
MAP = '''
arrow.2.squarepath repeat
arrow.clockwise refresh
arrow.clockwise.circle.fill refresh
arrow.counterclockwise restore
arrow.down.circle download
arrow.down.right.and.arrow.up.left close_fullscreen
arrow.left arrow_back
arrow.right arrow_forward
arrow.triangle.2.circlepath repeat
arrow.triangle.branch forgejo_branch
arrow.up.arrow.down swap_vert
arrow.up.arrow.down.circle.fill swap_vert
arrow.up.circle upgrade
arrow.up.forward.app open_in_new
arrow.up.left.and.arrow.down.right fullscreen
arrow.uturn.backward replay
arrow.uturn.backward.circle replay
antenna.radiowaves.left.and.right cell_tower
app.badge app_badging
app.badge.fill app_badging
at alternate_email
cld.logout logout
cld.storage storage
bell.badge notifications
bell.badge.fill notifications
bell.slash notifications_off
bubble.left.and.bubble.right chat
bubble.left.and.bubble.right.fill chat
bubble.left.fill chat_bubble
bubble.left chat_bubble
calendar calendar_month
calendar.badge.clock calendar_clock
camera.filters flare
camera.viewfinder screenshot_region
capsule pill
car.fill directions_car
character text_fields
character.cursor.ibeam edit
chart.line.uptrend.xyaxis trending_up
chart.xyaxis.line timeline
checkmark check
checkmark.circle check_circle
checkmark.circle.fill check_circle
checkmark.seal verified
checkmark.seal.fill verified
chevron.down keyboard_arrow_down
chevron.up keyboard_arrow_up
chevron.left chevron_left
chevron.right chevron_right
circle =radio_button_unchecked
circle.circle animation
circle.grid.2x2.fill apps
circle.lefthalf.filled contrast
clock schedule
clock.arrow.circlepath history
clock.badge schedule
cloud cloud
cloud.fill cloud
cpu smart_toy
curlybraces.square data_object
dial.medium tune
doc description
doc.fill description
doc.on.clipboard content_paste
doc.on.doc content_copy
doc.text article
doc.text.fill article
doc.text.magnifyingglass find_in_page
dock.rectangle view_compact
dot.radiowaves.left.and.right sensors
drop.fill water_drop
ellipsis.circle more_horiz
ellipsis.circle.fill more_horiz
envelope mail
envelope.open.fill drafts
exclamationmark.triangle warning
exclamationmark.triangle.fill warning
eye visibility
eye.fill visibility
eye.slash visibility_off
eye.slash.fill visibility_off
eye.slash.circle.fill visibility_off
face.smiling mood
face.smiling.inverse mood
faceid ar_on_you
flag.2.crossed flag
flame local_fire_department
flame.fill local_fire_department
folder folder
folder.badge.plus create_new_folder
forward.fill fast_forward
gauge.with.dots.needle.50percent speed
gearshape settings
gearshape.fill settings
globe language
globe.europe.africa.fill public
hammer construction
hammer.fill construction
hand.raised.fill back_hand
hand.tap touch_app
hare cruelty_free
heart favorite_border
heart.circle favorite_border
heart.circle.fill favorite_border
heart.fill favorite_fill
heart.text.square volunteer_activism
hourglass hourglass_empty
house home
icloud.and.arrow.up cloud_upload
info.circle info
info.circle.fill info
iphone mobile
iphone.slash mobile_off
key key
keyboard keyboard
ladybug bug_report
ladybug.fill bug_report
leaf.fill eco
light.beacon.max.fill e911_emergency
lightbulb.fill lightbulb
link link
list.bullet format_list_bulleted
list.bullet.rectangle list_alt
list.number format_list_numbered
lock lock
lock.fill lock
lock.iphone mobile_lock_portrait
lock.open lock_open
magnifyingglass search
mappin.and.ellipse place
minus.circle do_not_disturb_on
minus.circle.fill do_not_disturb_on
number tag
number.circle _123
number.square pin
paintbrush brush
paintpalette palette
paintpalette.fill palette
paperplane telegram_plane
paperplane.fill telegram_plane
pencil edit
pencil.circle.fill edit
person.2 group
person.2.fill group
person.2.wave.2 group
person.3 groups
person.crop.circle account_circle
person.crop.circle.fill account_circle
person.crop.circle.badge account_circle
person.crop.circle.badge.checkmark how_to_reg
person.crop.circle.badge.clock account_circle
person.crop.circle.badge.exclamationmark person_alert
person.crop.circle.badge.plus person_add
person.crop.circle.badge.xmark person_off
person.crop.square account_box
person.crop.square.filled.and.at.rectangle contact_page
person.fill person
person.fill.badge.plus person_add
person.text.rectangle badge
photo image
photo.fill image
photo.on.rectangle photo_library
photo.on.rectangle.angled wallpaper
pin.fill push_pin
pin.slash keep_off
play.circle play_circle
play.circle.fill play_circle
play.rectangle smart_display
play.rectangle.fill smart_display
plus add
plus.app add_box
plus.circle.fill add_circle
rays flare
rectangle.bottomhalf.filled bottom_navigation
rectangle.dashed crop_free
rectangle.expand.vertical height
rectangle.fill crop_16_9
rectangle.roundedtop rounded_corner
rectangle.split.1x2 splitscreen
rectangle.split.3x1 view_column
rectangle.stack stacks
rublesign.circle currency_ruble
rublesign.circle.fill currency_ruble
seal workspace_premium
seal.fill workspace_premium
server.rack dns
shield.lefthalf.filled shield
slider.horizontal.3 tune
snowflake ac_unit
sparkle flare
sparkle.magnifyingglass search
sparkles auto_awesome
speaker.wave.2.fill volume_up
speaker.wave.3 volume_up
speedometer speed
square.and.arrow.down download
square.and.arrow.up upload
square.and.arrow.up.on.square upload
square.dashed select
square.grid.2x2 grid_view
square.grid.2x2.fill grid_view
square.grid.3x3.fill grid_on
square.grid.3x3.square apps
square.on.circle category
square.on.square filter_none
square.stack layers
square.stack.3d.up layers
star star
star.circle star
star.circle.fill star
star.fill star
sun.max.trianglebadge.exclamationmark hdr_off
swatchpalette palette
switch.2 toggle_on
text.alignleft notes
text.bubble chat_bubble
textformat text_fields
textformat.abc text_fields
textformat.size format_size
textformat.size.smaller text_decrease
ticket redeem
tortoise speed
tortoise.fill speed
touchid fingerprint
transform.translation.x swap_horiz
transform.translation.y swap_vert
trash delete
trash.slash restore_from_trash
tray.full inbox
wand.and.stars gradient
water.waves waves
waveform graphic_eq
waveform.path vibration
waveform.path.ecg ecg_heart
wind air
wrench.and.screwdriver build
xmark close
xmark.circle cancel
xmark.circle.fill cancel
music_note music_note
birthday.cake.fill cake
character.bubble translate
translate translate
delete.left backspace
forward.end skip_next
gift.fill redeem
hand.raised back_hand
hand.thumbsdown thumb_down
hand.thumbsup thumb_up
music.note music_note
music.note.list queue_music
music.note.house library_music
pause.fill pause
play.fill play_arrow
repeat repeat
repeat.1 repeat_one
scope my_location
speaker.fill volume_mute
square.and.pencil edit_square
stop.fill stop
flare flare
extension extension
public public
update update
eye_open eye_open
telegram telegram_plane
forum forum
creditcard credit_card
nosign block
bell notifications
rectangle.3.group view_compact
asterisk emergency
arrow.up.and.down.and.arrow.left.and.right open_with
4k.tv hd
animation animation
play_arrow_fill play_arrow_fill
play_arrow play_arrow
pause_fill pause_fill
skip_next_fill skip_next_fill
skip_previous_fill skip_previous_fill
swap_horiz swap_horiz
repeat_one repeat_one
favorite favorite
favorite_fill favorite_fill
keyboard_arrow_down keyboard_arrow_down
account_circle account_circle
share share
lyrics lyrics
queue_music queue_music
graphic_eq graphic_eq
download download
add add
settings settings
library_music library_music
library_music_fill library_music_fill
search search
arrow_back arrow_back
'''


def reference(path):
    src = pathlib.Path(path).read_text()
    out = {}
    for m in re.finditer(r'paths\.put\("([^"]+)",\s*((?:"[^"]*"\s*\+?\s*)+)\)', src):
        out[m.group(1)] = ''.join(re.findall(r'"([^"]*)"', m.group(2)))
    return out


def from_path(d):
    ops, tok = [], re.findall(r'[MLCZ]|-?\d+(?:\.\d+)?', d)
    i = 0
    while i < len(tok):
        c = tok[i]; i += 1
        n = {'M': 2, 'L': 2, 'C': 6, 'Z': 0}[c]
        ops.append((c, [float(v) for v in tok[i:i + n]])); i += n
    return ops


def from_font(font, gs, name, outlined):
    cmap = font.getBestCmap()
    g = name if name in gs else None
    if g is None:
        raise SystemExit(f'no glyph {name}')
    if not outlined and name + '.fill' in gs:
        g = name + '.fill'
    rec = DecomposingRecordingPen(gs); gs[g].draw(rec)
    s = 24 / font['head'].unitsPerEm
    P = lambda p: (p[0] * s, 24 - p[1] * s)
    ops, cur = [], None
    for op, a in rec.value:
        if op == 'moveTo': cur = a[0]; ops.append(('M', [*P(cur)]))
        elif op == 'lineTo': cur = a[0]; ops.append(('L', [*P(cur)]))
        elif op == 'curveTo': ops.append(('C', [v for p in a for v in P(p)])); cur = a[-1]
        elif op == 'qCurveTo':
            if a[-1] is None:
                raise SystemExit(f'{name}: contour without on-curve points')
            for c, e in decomposeQuadraticSegment(a):
                c1 = (cur[0] + 2 / 3 * (c[0] - cur[0]), cur[1] + 2 / 3 * (c[1] - cur[1]))
                c2 = (e[0] + 2 / 3 * (c[0] - e[0]), e[1] + 2 / 3 * (c[1] - e[1]))
                ops.append(('C', [*P(c1), *P(c2), *P(e)])); cur = e
        elif op in ('closePath', 'endPath'): ops.append(('Z', []))
    return ops


def main():
    ref = reference(sys.argv[1]) if len(sys.argv) > 1 else {}
    font = instancer.instantiateVariableFont(TTFont(FONT), {'FILL': 0, 'GRAD': 0, 'opsz': 24, 'wght': 400})
    gs = font.getGlyphSet()
    pairs = [l.split() for l in MAP.strip().splitlines()]
    assert len({a for a, _ in pairs}) == len(pairs), 'a name twice'
    order, data, start = [], [], {}
    CODE = {'M': 0, 'L': 1, 'C': 2, 'Z': 3}
    for _, target in pairs:
        if target in start: continue
        name = target.lstrip('=')
        ops = from_path(ref[name]) if name in ref and target == name else from_font(font, gs, name, target != name)
        start[target] = len(data); order.append(target)
        for c, v in ops:
            data.append(CODE[c])
            data += [min(65535, max(0, round((x + 4) * 2048))) for x in v]
        data.append(9)
    pairs.sort()
    lines = ['// Written by tools/gen-glyphs.py — do not edit.',
             '// Material Symbols Rounded (Google, Apache License 2.0): filled, weight 400, 24-unit grid.',
             '// ops: 0 move, 1 line, 2 cubic, 3 close, 9 end; a coordinate is (value + 4) * 2048.', '#pragma once', '#include <stdint.h>',
             f'static const uint16_t kCLDGlyphPath[{len(data)}] = {{']
    for i in range(0, len(data), 24): lines.append(','.join(map(str, data[i:i + 24])) + ',')
    lines += ['};', 'typedef struct { const char *name; uint32_t at; } CLDGlyphEntry;   // sorted by name', f'static const CLDGlyphEntry kCLDGlyphs[{len(pairs)}] = {{']
    lines += [f'    {{ "{a}", {start[t]} }},   // {t.lstrip("=")}' for a, t in pairs]
    lines += ['};', '']
    OUT.write_text('\n'.join(lines))
    print(f'{len(pairs)} names, {len(order)} pictures, {len(data) * 2 // 1024} KB; from the reference: {sum(1 for t in order if t in ref)}')


main()
