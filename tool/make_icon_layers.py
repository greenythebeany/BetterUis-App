"""Builds the adaptive launcher icon layers from the extension's icons/icon.jpg.

foreground.png  - white glyph on transparent, centred in the 66/108 safe zone
monochrome.png  - same glyph (Android 13+ themed icons, Nothing OS icon packs)
background colour is sampled from the tile and printed for pubspec.yaml.

usage: python tool/make_icon_layers.py ../BetterAis/icons/icon.jpg assets/icon
"""
import sys
from PIL import Image, ImageFilter

src, out = sys.argv[1], sys.argv[2]
im = Image.open(src).convert('RGB')
W, H = im.size
bg = im.getpixel((int(W * 0.25), int(H * 0.30)))
print('background #%02x%02x%02x' % bg)

# tile interior only (skip the checkerboard and the 3D edge)
x0, y0, x1, y1 = int(W * 0.26), int(H * 0.31), int(W * 0.74), int(H * 0.69)
tile = im.crop((x0, y0, x1, y1))
# alpha = how far a pixel is from the maroon towards white (anti-aliased edges)
def alpha(p):
    t = min(max((p[1] - bg[1]) / (240 - bg[1]), 0.0), 1.0)
    return int(round(t * 255))
mask = Image.new('L', tile.size)
mask.putdata([alpha(p) for p in tile.get_flattened_data()])
mask = mask.point(lambda v: 0 if v < 40 else v)
box = mask.getbbox()
glyph = mask.crop(box)
gw, gh = glyph.size

N = 1024
diag = (gw ** 2 + gh ** 2) ** 0.5
scale = (N * 0.56) / diag
glyph = glyph.resize((round(gw * scale), round(gh * scale)), Image.LANCZOS)
canvas = Image.new('L', (N, N), 0)
canvas.paste(glyph, ((N - glyph.width) // 2, (N - glyph.height) // 2))
layer = Image.new('RGBA', (N, N), (255, 255, 255, 0))
layer.putalpha(canvas)
layer.save(f'{out}/foreground.png')
layer.save(f'{out}/monochrome.png')
# legacy (pre-Android 8) icon: glyph on the maroon tile
legacy = Image.new('RGBA', (N, N), bg + (255,))
legacy.alpha_composite(layer)
legacy.save(f'{out}/legacy.png')
