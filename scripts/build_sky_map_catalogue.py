#!/usr/bin/env python3
"""Pack VizieR I/239 TSV rows for Astr's offline sky map.

Request HIP,Vmag,RAICRS,DEICRS,Plx,pmRA,pmDE,B-V. Keep all rows through
V=11, or use a narrower input with all 711 anchor/line stars present.
"""
import argparse
import collections
import json
import math
from pathlib import Path
import struct


# HEALPix NESTED indexing, with order 2 (192 cells).
def tile_for(ra, dec):
    nside = 4
    z = math.sin(dec)
    za = abs(z)
    longitude = (ra % (2 * math.pi)) / (math.pi / 2)
    if za <= 2 / 3:
        a = nside * (0.5 + longitude)
        p = int(a - nside * z * 0.75)
        q = int(a + nside * z * 0.75)
        i, j = p // nside, q // nside
        face = (i | 4) if i == j else i if i < j else j + 8
        x, y = q % nside, nside - p % nside - 1
    else:
        quadrant = int(longitude)
        scale = nside * math.sqrt(3 * (1 - za))
        p = min(nside - 1, int((longitude - quadrant) * scale))
        q = min(nside - 1, int((1 - longitude + quadrant) * scale))
        face = quadrant if z >= 0 else quadrant + 8
        x, y = (nside - q - 1, nside - p - 1) if z >= 0 else (p, q)
    intra = sum(((x >> i) & 1) << (2 * i) | ((y >> i) & 1) << (2 * i + 1) for i in range(2))
    return face * nside**2 + intra


def catalog_rows(paths):
    for path in paths:
        for line in path.read_text().splitlines():
            fields = line.split('\t')
            if len(fields) != 8 or not fields[0].strip().isdigit():
                continue
            hip, mag, ra, dec, _, pm_ra, pm_dec, bv = fields
            if not (mag.strip() and ra.strip() and dec.strip()):
                continue
            yield (int(hip), float(mag), math.radians(float(ra)),
                   math.radians(float(dec)), float(pm_ra.strip() or 0),
                   float(pm_dec.strip() or 0), float(bv.strip() or 0.55))


def direction(row):
    _, _, ra, dec, *_ = row
    return math.cos(ra) * math.cos(dec), math.sin(ra) * math.cos(dec), math.sin(dec)


def write_table(path, rows):
    with path.open('wb') as output:
        for row in sorted(rows, key=lambda value: (value[1], value[0])):
            output.write(struct.pack('<I6f', *row))


def write_boundaries(assets):
    boundaries = []
    for line in (assets / 'boundaries.dat').read_text().splitlines():
        if line.startswith('#') or not line.strip():
            continue
        start, end, dec, code = line.split()
        boundaries.append((float(start), float(end), float(dec), code))
    ra_grid = sorted({p for edge in boundaries for p in edge[:2]})
    dec_grid = sorted({edge[2] for edge in boundaries} | {90})
    ra_index = {v: i for i, v in enumerate(ra_grid)}
    dec_index = {v: i for i, v in enumerate(dec_grid)}
    width = len(ra_grid) - 1
    height = len(dec_grid) - 1
    cells = [[None] * width for _ in range(height)]
    # The first Roman row matching a coordinate owns the cell.
    for start, end, dec, code in reversed(boundaries):
        left, right = ra_index[start], ra_index[end]
        for row in cells[dec_index[dec]:]:
            row[left:right] = [code] * (right - left)
    edges = collections.defaultdict(list)
    for y, row in enumerate(cells):
        for x, code in enumerate(row):
            horizontal = (ra_grid[x], dec_grid[y], ra_grid[x + 1], dec_grid[y])
            vertical = (ra_grid[x], dec_grid[y], ra_grid[x], dec_grid[y + 1])
            if y > 0 and (other := cells[y - 1][x]) != code:
                edges[code].append(horizontal)
                edges[other].append(horizontal)
            if (other := row[x - 1]) != code:
                edges[code].append(vertical)
                edges[other].append(vertical)
    (assets / 'edges.json').write_text(json.dumps(edges, separators=(',', ':')) + '\n')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('inputs', nargs='+', type=Path)
    parser.add_argument('--assets', type=Path, default=Path('assets/sky_map'))
    args = parser.parse_args()
    assets = args.assets
    patterns = json.loads((assets / 'constellations.json').read_text())['constellations']
    anchors = {a['hip'] for p in patterns for a in p.get('image', {}).get('anchors', [])}
    graph = {s for p in patterns for line in p['lines'] for s in line if isinstance(s, int)}
    pinned = anchors | graph
    by_id = {row[0]: row for row in catalog_rows(args.inputs)}
    if missing := pinned - by_id.keys():
        parser.error(f'Missing Hipparcos records: {sorted(missing)}')
    bright = []
    tiles = collections.defaultdict(list)
    for row in by_id.values():
        hip, mag, ra, dec, *_ = row
        if mag <= 6.5 or hip in pinned:
            bright.append(row)
        elif mag <= 11:
            tiles[tile_for(ra, dec)].append(row)
    write_table(assets / 'bright.bin', bright)
    manifest = []
    for index, rows in sorted(tiles.items()):
        cell = [direction(row) for row in rows]
        mean = [sum(axis) for axis in zip(*cell)]
        norm = math.sqrt(sum(a * a for a in mean))
        center = [a / norm for a in mean]
        radius = max(math.acos(max(-1, min(1, sum(a * b for a, b in zip(center, point))))) for point in cell)
        manifest.append([index, *center, radius + 0.01])
        write_table(assets / 'tiles' / f'{index}.bin', rows)
    (assets / 'tiles.json').write_text(json.dumps(manifest, separators=(',', ':')) + '\n')
    write_boundaries(assets)
    print(f'{len(bright)} pinned records and {sum(map(len, tiles.values()))} deeper records in {len(manifest)} HEALPix cells')


if __name__ == '__main__':
    main()
