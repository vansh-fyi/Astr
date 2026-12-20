#!/usr/bin/env python3
"""Draw the dot-and-line constellation icons from the Sky Map data.

Usage: python3 scripts/build_constellation_icons.py

Needs Pillow. The ten hand-made icons are never overwritten; their per-pixel
median supplies the shared cloud background. Line patterns come from
Stellarium (CC BY-SA, see NOTICE); star positions from Hipparcos.
"""
import json, math, struct, unicodedata
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

repo = Path(__file__).resolve().parents[1]
out = repo / 'assets/icons/constellations'
ORIGINALS = ('andromeda', 'cassiopeia', 'crux', 'cygnus', 'gemini', 'leo', 'lyra',
             'orion', 'scorpius', 'ursa_major')
SIZE, SS = 170, 8

# Shared cloud: per-pixel median of the existing icons removes their lines.
refs = [Image.open(out / f'{n}.webp').convert('RGBA') for n in ORIGINALS]
data = [list(r.getdata()) for r in refs]
bg = Image.new('RGBA', (SIZE, SIZE))
bg.putdata([tuple(sorted(d[i][c] for d in data)[len(data) // 2] for c in range(4)) for i in range(SIZE * SIZE)])

raw = (repo / 'assets/sky_map/bright.bin').read_bytes()
stars = {r[0]: r for r in struct.iter_unpack('<I6f', raw)}
clean = bg.filter(ImageFilter.MedianFilter(7))
bg.paste(clean.crop((60, 60, 110, 110)), (60, 60))
patterns = json.loads((repo / 'assets/sky_map/constellations.json').read_text())['constellations']

def vec(h):
    _, _, ra, dec, *_ = stars[h]
    return (math.cos(dec) * math.cos(ra), math.cos(dec) * math.sin(ra), math.sin(dec))
dot = lambda a, b: sum(x * y for x, y in zip(a, b))

def render(p):
    lines = [[h for h in l if isinstance(h, int)] for l in p['lines']]
    ids = sorted({h for l in lines for h in l})
    m = [sum(a) for a in zip(*map(vec, ids))]
    n = math.sqrt(dot(m, m)); m = [a / n for a in m]
    ra, dec = math.atan2(m[1], m[0]), math.asin(m[2])
    east = (-math.sin(ra), math.cos(ra), 0)
    north = (-math.sin(dec) * math.cos(ra), -math.sin(dec) * math.sin(ra), math.cos(dec))
    pts = {}
    for h in ids:  # stereographic, north up, east left (as seen in the sky)
        v = vec(h); k = 2 / (1 + dot(v, m))
        pts[h] = (-k * dot(v, east), -k * dot(v, north))
    xs, ys = [q[0] for q in pts.values()], [q[1] for q in pts.values()]
    scale = 154 * SS / max(max(xs) - min(xs), max(ys) - min(ys))
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    pos = {h: ((x - cx) * scale + SIZE * SS / 2, (y - cy) * scale + SIZE * SS / 2) for h, (x, y) in pts.items()}
    layer = Image.new('RGBA', (SIZE * SS, SIZE * SS), (70, 120, 230, 0))
    d = ImageDraw.Draw(layer)
    for l in lines:
        for a, b in zip(l, l[1:]):
            d.line([pos[a], pos[b]], fill=(70, 120, 230, 255), width=int(0.85 * SS))
    for h, (x, y) in pos.items():
        mag = stars[h][1]
        r = (3.6 if mag < 2 else 2.8 if mag < 3 else 2.0 if mag < 4 else 1.5) * SS
        d.ellipse([x - r, y - r, x + r, y + r], fill=(120, 165, 245, 255))
        d.ellipse([x - r * .65, y - r * .65, x + r * .65, y + r * .65], fill=(255, 255, 255, 255))
    return Image.alpha_composite(bg, layer.resize((SIZE, SIZE), Image.LANCZOS))

written = 0
for p in patterns:
    name = unicodedata.normalize('NFKD', p['common_name']['native']).encode('ascii', 'ignore').decode()
    slug = name.lower().replace(' ', '_')
    if slug not in ORIGINALS:
        render(p).save(out / f'{slug}.webp', lossless=True)
        written += 1
print(f'{written} icons written to {out}')
