"""Regenerate every platform's app icon from assets/icon/icon.png.

Needs Pillow. Run from the repo root: python3 tool/make_icons.py
"""
import json
import re
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

BG, WHITE, ORANGE = (0x00, 0x6D, 0x68), (0xF4, 0xF7, 0xF6), (0xD9, 0x57, 0x20)
SIZE = 1024
RES = Path('android/app/src/main/res')
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def extract():
    """Split the artwork into a clean transparent symbol, dropping bg texture."""
    src = Image.open('assets/icon/icon.png').convert('RGB')
    src = src.resize((SIZE, SIZE), Image.LANCZOS)
    # Red is ~0 in the background and high in both symbol colors.
    r, _, b = src.split()
    is_orange = ImageChops.subtract(r, b).point(lambda v: 255 if v > 60 else 0)
    box = is_orange.getbbox()
    pad = 6
    box = (box[0] - pad, box[1] - pad, box[2] + pad, box[3] + pad)

    def ramp(top):
        lo, hi = top * 0.12, top * 0.92
        return lambda v: max(0, min(255, round((v - lo) * 255 / (hi - lo))))

    alpha = r.point(ramp(WHITE[0]))
    dot = Image.new('L', (SIZE, SIZE), 0)
    ImageDraw.Draw(dot).ellipse(box, fill=255)
    alpha.paste(r.point(ramp(ORANGE[0])), (0, 0), dot)
    color = Image.new('RGB', (SIZE, SIZE), WHITE)
    color.paste(ORANGE, (0, 0), dot)
    color.putalpha(alpha)
    return color


def scaled(symbol, factor):
    n = round(SIZE * factor)
    out = Image.new('RGBA', (SIZE, SIZE), WHITE + (0,))
    out.paste(symbol.resize((n, n), Image.LANCZOS), ((SIZE - n) // 2,) * 2)
    return out


def rounded(img, inset, radius):
    """Clip to a rounded square with a transparent margin."""
    big = Image.new('L', (SIZE * 4, SIZE * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle(
        (inset * 4, inset * 4, (SIZE - inset) * 4 - 1, (SIZE - inset) * 4 - 1),
        radius * 4, fill=255)
    n = SIZE - 2 * inset
    out = Image.new('RGBA', (SIZE, SIZE), BG + (0,))
    out.paste(img.resize((n, n), Image.LANCZOS), (inset, inset))
    out.putalpha(big.resize((SIZE, SIZE), Image.LANCZOS))
    return out


def save(img, path, px):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((px, px), Image.LANCZOS).save(path, optimize=True)


symbol = extract()
square = Image.new('RGBA', (SIZE, SIZE), BG + (255,))
square.alpha_composite(symbol)
square = square.convert('RGB')  # iOS rejects icons with alpha
tile = rounded(square, 0, 200)
mac = rounded(square, 100, 185)

# Android: the adaptive safe zone is a circle of 66/108 of the canvas.
foreground = scaled(symbol, 0.78)
for name, d in DENSITIES.items():
    save(tile, RES / f'mipmap-{name}/ic_launcher.png', round(48 * d))
    save(foreground, RES / f'mipmap-{name}/ic_launcher_foreground.png', round(108 * d))
# Status bar icon: only its alpha is used, so crop to the symbol and keep it big.
box = symbol.getchannel('A').getbbox()
side = round(max(box[2] - box[0], box[3] - box[1]) * 24 / 22)
status = Image.new('RGBA', (side, side), (255, 255, 255, 0))
white = Image.new('RGBA', symbol.size, (255, 255, 255, 255))
white.putalpha(symbol.getchannel('A'))
white = white.crop(box)
status.paste(white, ((side - white.width) // 2, (side - white.height) // 2))
for name, d in DENSITIES.items():
    save(status, RES / f'drawable-{name}/ic_notification.png', round(24 * d))
(RES / 'mipmap-anydpi-v26').mkdir(exist_ok=True)
(RES / 'mipmap-anydpi-v26/ic_launcher.xml').write_text('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
(RES / 'values/ic_launcher_background.xml').write_text('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#%02X%02X%02X</color>
</resources>
''' % BG)

for base, art in (('ios', square), ('macos', mac)):
    folder = Path(base, 'Runner/Assets.xcassets/AppIcon.appiconset')
    for item in json.loads((folder / 'Contents.json').read_text())['images']:
        px = float(item['size'].split('x')[0]) * int(re.sub('x', '', item['scale']))
        save(art, folder / item['filename'], round(px))

for px in (192, 512):
    save(tile, f'web/icons/Icon-{px}.png', px)
    save(square, f'web/icons/Icon-maskable-{px}.png', px)
save(tile, 'web/favicon.png', 32)
tile.save('windows/runner/resources/app_icon.ico',
          sizes=[(s, s) for s in (16, 24, 32, 48, 64, 128, 256)])
save(square, 'assets/icon/play_store_512.png', 512)
