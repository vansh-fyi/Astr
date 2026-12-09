"""Pinned legacy-ladder brightness field shared by the re-measurement and the release builder.

The recipe has one definition and two evaluation paths:

* the station path in this module computes one H3 centre from a local window;
* the tile path in build_zone_release.py computes every owned centre of a tile.

Both paths must give the same float32 radiance and r. The field is the production scatter
recipe of scripts/apply_skyglow.py (kernel, aligned stride-12 coarse grid, nearest coarse cell,
direct plus scatter), evaluated at H3 cell centres:

  C = mean of max(v, 0) over aligned stride x stride native blocks. Coarse rows [0, H // s) and
      columns [0, W // s) only; leftover native rows and columns are never sources.
      Summation is float64 in a fixed order, so the value never depends on the tile layout.
  S = C correlated with the production kernel (float32 kernel values, float64 direct sum). Zero
      beyond the raster's latitude extent. Periodic in longitude when the coarse grid spans
      exactly 360 degrees (production zero-padded at +/-180 degrees, see LONGITUDE_RULE).
  E = float32(max(v, 0)) + float32(max(S, 0)) at the native pixel holding the H3 centre, where S
      is taken from coarse cell (min(row // s, H // s - 1), min(col // s, W // s - 1)).
  r = float32(legacy_ratio_from_radiance(E)). A cell is stored only when r >= float32(edge0).

Nodata rule: the VNL raster declares no nodata value. Any non-finite pixel, or a pixel equal to
a declared nodata value, inside a window the field needs raises NodataError. The builder never
certifies darkness from missing input.
"""

from dataclasses import dataclass
import math

import numpy as np
from rasterio.windows import Window

import astr_zone

RECIPE_ID = "legacy-scatter-centre-v1"
STRIDE = 12
PIXEL_KM = 5.55
LONGITUDE_RULE = ("Periodic coarse grid in longitude (7200 coarse columns x 12 pixels = 360 degrees). "
                  "Production zero-padded at the raster's +/-180 degree edges, so cells within 80 km of "
                  "the antimeridian received scatter from one side only.")
LEGACY_EXPONENT = 0.4 * astr_zone.LEGACY_SQM_SLOPE
LEGACY_GAIN = astr_zone.LEGACY_SQM_GAIN


class NodataError(ValueError):
    """The field window contains missing or non-finite input."""


@dataclass(frozen=True)
class Recipe:
    fraction: float
    L_km: float
    d0_km: float
    beta: float
    rmaxKm: float
    stride: int = STRIDE
    pixelKm: float = PIXEL_KM

    @classmethod
    def from_parameters(cls, parameters, stride=STRIDE, pixel_km=PIXEL_KM):
        return cls(float(parameters["fraction"]), float(parameters["L_km"]), float(parameters["d0_km"]),
                   float(parameters["beta"]), float(parameters["rmaxKm"]), int(stride), float(pixel_km))

    @property
    def radius(self):
        return int(self.rmaxKm / self.pixelKm) + 1

    def kernel32(self):
        """Production kernel: centre zeroed, truncated at rmax, float32 like apply_skyglow."""
        radius = self.radius
        kernel = np.zeros((2 * radius + 1, 2 * radius + 1), dtype=np.float64)
        for y in range(-radius, radius + 1):
            for x in range(-radius, radius + 1):
                distance = math.sqrt((y * self.pixelKm)**2 + (x * self.pixelKm)**2)
                if 0.5 <= distance <= self.rmaxKm:
                    kernel[y + radius, x + radius] = (
                        self.fraction * math.exp(-distance / self.L_km)
                        / (1.0 + (distance / self.d0_km)**self.beta)
                    )
        return kernel.astype(np.float32)

    def kernel64(self):
        return self.kernel32().astype(np.float64)

    def describe(self):
        return {
            "id": RECIPE_ID, "fraction": self.fraction, "L_km": self.L_km, "d0_km": self.d0_km,
            "beta": self.beta, "rmaxKm": self.rmaxKm, "stride": self.stride, "pixelKm": self.pixelKm,
            "kernelRadiusCoarse": self.radius,
            "coarse": "float64 mean of max(v, 0) over aligned stride blocks, fixed summation order",
            "scatter": "float64 direct correlation with the float32 production kernel, zero beyond latitude extent",
            "longitude": LONGITUDE_RULE,
            "combine": "float32(max(v, 0)) + float32(max(S, 0)) at the centre's native pixel",
            "ratio": "float32(legacy_ratio_from_radiance(E)) = float32((1 + 2E)^0.68 - 1)",
            "nodata": "non-finite or declared-nodata input inside a needed window fails the build",
        }


@dataclass(frozen=True)
class Grid:
    width: int
    height: int
    a: float
    left: float
    e: float
    top: float
    stride: int
    nodata: float | None = None

    @classmethod
    def from_raster(cls, raster, stride=STRIDE):
        t = raster.transform
        if raster.crs is None or raster.crs.to_epsg() != 4326 or t.b != 0 or t.d != 0 or t.e >= 0:
            raise ValueError("The field requires a north-up rectilinear WGS84 raster")
        return cls(raster.width, raster.height, t.a, t.c, t.e, t.f, stride, raster.nodata)

    @property
    def ch(self):
        return self.height // self.stride

    @property
    def cw(self):
        return self.width // self.stride

    @property
    def periodic(self):
        return abs(self.cw * self.stride * self.a - 360.0) < self.a / 2

    @property
    def bottom(self):
        return self.top + self.height * self.e

    def pixel_of(self, lat, lon):
        """Native pixel holding a point (floor of the inverse affine)."""
        return math.floor((lat - self.top) / self.e), math.floor((lon - self.left) / self.a)

    def pixels_of(self, lats, lons):
        rows = np.floor((np.asarray(lats, dtype=np.float64) - self.top) / self.e).astype(np.int64)
        cols = np.floor((np.asarray(lons, dtype=np.float64) - self.left) / self.a).astype(np.int64)
        return rows, cols

    def coarse_of(self, row, col):
        return min(row // self.stride, self.ch - 1), min(col // self.stride, self.cw - 1)

    def coarse_rows(self, rows):
        return np.minimum(np.asarray(rows) // self.stride, self.ch - 1)

    def coarse_cols(self, cols):
        return np.minimum(np.asarray(cols) // self.stride, self.cw - 1)

    def describe(self):
        return {"width": self.width, "height": self.height, "pixelDeg": self.a, "left": self.left,
                "top": self.top, "bottom": self.bottom, "coarseRows": self.ch, "coarseCols": self.cw,
                "periodicLongitude": self.periodic}


def checked(values, grid):
    values = np.asarray(values)
    bad = ~np.isfinite(values)
    if grid.nodata is not None:
        bad |= values == grid.nodata
    if np.any(bad):
        raise NodataError(f"{int(bad.sum())} missing or non-finite pixels in the field window")
    return values


def read_native(raster, grid, row0, row1, col0, col1):
    """Native float32 pixels for rows [row0, row1) and columns [col0, col1) inside the raster."""
    if row1 <= row0 or col1 <= col0:
        return np.zeros((max(0, row1 - row0), max(0, col1 - col0)), dtype=np.float32)
    data = raster.read(1, window=Window(col0, row0, col1 - col0, row1 - row0), out_dtype=np.float32)
    return checked(data, grid)


def coarse_means(native, stride):
    """float64 block means in a fixed summation order (independent of the array's shape)."""
    ny, nx = native.shape[0] // stride, native.shape[1] // stride
    blocks = np.maximum(native[:ny * stride, :nx * stride], 0).astype(np.float64).reshape(ny, stride, nx, stride)
    total = np.zeros((ny, nx), dtype=np.float64)
    for i in range(stride):
        for j in range(stride):
            total += blocks[:, i, :, j]
    return total / float(stride * stride)


def column_segments(grid, cx0, cx1):
    """Split coarse columns [cx0, cx1) into (output offset, source start, length) runs."""
    segments = []
    x = cx0
    while x < cx1:
        if grid.periodic:
            source = x % grid.cw
            length = min(cx1 - x, grid.cw - source)
            segments.append((x - cx0, source, length))
        else:
            if x < 0:
                length = min(cx1, 0) - x
            elif x >= grid.cw:
                length = cx1 - x
            else:
                length = min(cx1, grid.cw) - x
                segments.append((x - cx0, x, length))
        x += length
    return segments


def read_coarse(raster, grid, cy0, cy1, cx0, cx1):
    """Coarse means for coarse rows [cy0, cy1) and columns [cx0, cx1), padded per the recipe."""
    out = np.zeros((cy1 - cy0, cx1 - cx0), dtype=np.float64)
    y0, y1 = max(cy0, 0), min(cy1, grid.ch)
    if y1 <= y0:
        return out
    s = grid.stride
    for offset, source, length in column_segments(grid, cx0, cx1):
        native = read_native(raster, grid, y0 * s, y1 * s, source * s, (source + length) * s)
        out[y0 - cy0:y1 - cy0, offset:offset + length] = coarse_means(native, s)
    return out


def combine(direct, scatter):
    """E = float32(max(v, 0)) + float32(max(S, 0)) in float32 arithmetic."""
    direct32 = np.maximum(np.asarray(direct, dtype=np.float32), np.float32(0))
    scatter32 = np.asarray(np.maximum(scatter, 0.0), dtype=np.float64).astype(np.float32)
    return direct32 + scatter32


def ratio64(radiance):
    radiance = np.asarray(radiance, dtype=np.float64)
    positive = np.maximum(radiance, 0.0)
    return np.where(radiance > 0, np.power(1.0 + LEGACY_GAIN * positive, LEGACY_EXPONENT) - 1.0, 0.0)


def ratio32(radiance):
    return ratio64(radiance).astype(np.float32)


def threshold_radiance(edge):
    """Smallest float32 radiance whose float32 ratio reaches float32(edge)."""
    target = np.float32(edge)
    lo, hi = np.float32(0), np.float32(1e6)
    if ratio32(hi) < target:
        raise ValueError("Edge is beyond the radiance search range")
    lo_bits, hi_bits = int(lo.view(np.int32)), int(hi.view(np.int32))
    while hi_bits - lo_bits > 1:
        mid = (lo_bits + hi_bits) // 2
        if ratio32(np.int32(mid).view(np.float32)) >= target:
            hi_bits = mid
        else:
            lo_bits = mid
    return float(np.int32(hi_bits).view(np.float32))


def station_scatter(raster, grid, recipe, cy, cx, kernel64=None):
    """Scatter at one coarse cell by an explicit windowed dot product (the station path)."""
    kernel = recipe.kernel64() if kernel64 is None else kernel64
    radius = kernel.shape[0] // 2
    window = read_coarse(raster, grid, cy - radius, cy + radius + 1, cx - radius, cx + radius + 1)
    return float(np.sum(window * kernel))


def station_field(raster, grid, recipe, lat, lon, kernel64=None):
    """Radiance and r at one H3 centre: (row, col, float32 radiance, float32 r)."""
    row, col = grid.pixel_of(lat, lon)
    if not (0 <= row < grid.height and 0 <= col < grid.width):
        raise ValueError("Centre is outside the raster")
    cy, cx = grid.coarse_of(row, col)
    scatter = station_scatter(raster, grid, recipe, cy, cx, kernel64)
    direct = read_native(raster, grid, row, row + 1, col, col + 1)[0, 0]
    radiance = combine(direct, scatter)
    return row, col, np.float32(radiance), np.float32(ratio32(radiance))


def window_crosses_antimeridian(grid, recipe, cx):
    return grid.periodic and (cx - recipe.radius < 0 or cx + recipe.radius >= grid.cw)
