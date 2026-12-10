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
  D = the direct term (DIRECT_RULES):
      footprint-mean (release field, recipe legacy-scatter-footprint-v2): the area-weighted mean
          of max(v, 0) over the native pixels whose centres lie in the H3 res-8 cell; see
          FOOTPRINT_RULE. A cell holding no pixel centre uses the centre-pixel value.
      centre-pixel (v1, recipe legacy-scatter-centre-v1): max(v, 0) at the native pixel holding
          the H3 centre. Kept only so fallback-centre-evaluation.json stays reproducible.
  N = the near-field term (NEAR_RULES):
      none (v1 and v2): N = 0, so both fields stay exactly reproducible.
      own-block (release field of preregistration version 2, recipe legacy-scatter-footprint-nearfield-v3;
          owner decision 2026-12-09 #2, D-06 self-scatter): the production kernel at each native pixel's
          true geodesic distance from the H3 centre, over the s x s block of the centre's coarse cell (the
          block the production kernel gives zero weight), divided by s^2; see NEAR_FIELD_RULE. Both paths
          call the one per-cell helper near_field, so they agree in float32 by construction.
  E = float32(D) + float32(max(S + N, 0)), where S and N are taken at the coarse cell of the native
      pixel holding the H3 centre: (min(row // s, H // s - 1), min(col // s, W // s - 1)).
  r = float32(legacy_ratio_from_radiance(E)). A cell is stored only when r >= float32(edge0).

D-05: no aerosol, AQI or per-season value enters any term.

Nodata rule: the VNL raster declares no nodata value. Any non-finite pixel, or a pixel equal to
a declared nodata value, inside a window the field needs raises NodataError. The builder never
certifies darkness from missing input.
"""

from dataclasses import dataclass
import math

from h3.api import basic_int as h3i
import numpy as np
from rasterio.windows import Window

import astr_zone
from zone_profiles import geodesic_km

RECIPE_ID = "legacy-scatter-centre-v1"
FOOTPRINT_RECIPE_ID = "legacy-scatter-footprint-v2"
NEAR_RECIPE_ID = "legacy-scatter-footprint-nearfield-v3"
DIRECT_RULES = ("footprint-mean", "centre-pixel")
NEAR_RULES = ("none", "own-block")
# Verbatim copy of the committed preregistration version 2 fallbackRecipe.nearField.rule (99b4385);
# test_zone_legacy_recipe compares the two.
NEAR_FIELD_RULE = (
    "N = (1 / s^2) * sum over the native pixels p of B of K(d_p) * max(v_p, 0). B is the aligned s x s native "
    "block (s = 12; rows [cy*s, cy*s + s), columns [cx*s, cx*s + s)) of the coarse cell (cy, cx) that the "
    "production scatter is read from: the coarse cell of the native pixel holding the H3 res-8 centre, clamped "
    "to the last coarse row and column. This is the block whose production kernel weight is zero. d_p is the "
    "authalic-sphere great-circle distance (zone_profiles.geodesic_km) from the H3 centre to the centre of pixel "
    "p. K(d) = fraction * exp(-d / L) / (1 + (d / d0)^beta) with the production parameters, evaluated at the true "
    "distance with no 0.5 km exclusion and no truncation. Products and sums are float64, summed in ascending "
    "(row, column) order. The release radiance is E = float32(D) + float32(max(S + N, 0)), where D is the "
    "footprint-mean direct term and S is the production scatter at the same coarse cell."
)
NEAR_COMBINE = ("float32(footprint mean) + float32(max(S + N, 0)), S and N at the coarse cell of the native pixel "
                "holding the H3 centre")
H3_RESOLUTION = 8
FOOTPRINT_RULE = (
    "The area-weighted mean of max(v, 0) over the native pixels whose centres lie in the H3 res-8 cell "
    "(h3 latlng_to_cell of the pixel centre equals the cell, so every pixel belongs to exactly one cell). "
    "Weight = the pixel's spherical area, sin(north edge) - sin(south edge) of its row. Sums are float64 "
    "in ascending (row, column) order and the mean is rounded to float32. The pixel set is rows [0, H) and "
    "columns [0, W); on a periodic grid columns wrap modulo cw * s and the leftover column at +180 degrees, "
    "which shares the -180 degree meridian with column 0, is never a footprint pixel. Pixels outside the "
    "raster belong to no footprint. A cell with no pixel centre in it uses max(v, 0) at the native pixel "
    "holding its H3 centre (the v1 direct term)."
)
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
    direct: str = "footprint-mean"
    near: str = "none"

    def __post_init__(self):
        if self.direct not in DIRECT_RULES:
            raise ValueError(f"Unknown direct-term rule {self.direct!r}")
        if self.near not in NEAR_RULES:
            raise ValueError(f"Unknown near-field rule {self.near!r}")
        if self.near == "own-block" and self.direct != "footprint-mean":
            raise ValueError("The own-block near-field term is defined only with the footprint-mean direct term")

    @classmethod
    def from_parameters(cls, parameters, stride=STRIDE, pixel_km=PIXEL_KM, direct="footprint-mean", *, near="none"):
        return cls(float(parameters["fraction"]), float(parameters["L_km"]), float(parameters["d0_km"]),
                   float(parameters["beta"]), float(parameters["rmaxKm"]), int(stride), float(pixel_km), direct, near)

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

    def kernel_at(self, distances_km):
        """K(d) = fraction * exp(-d / L) / (1 + (d / d0)^beta) in float64 at true distances: no 0.5 km
        exclusion and no truncation at rmax (the near-field rule)."""
        d = np.asarray(distances_km, dtype=np.float64)
        return self.fraction * np.exp(-d / self.L_km) / (1.0 + (d / self.d0_km)**self.beta)

    def describe(self):
        """The recipe's identity. The centre-pixel description is the v1 text, unchanged."""
        description = {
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
        if self.direct == "footprint-mean":
            description.update({
                "id": FOOTPRINT_RECIPE_ID, "direct": FOOTPRINT_RULE,
                "combine": ("float32(footprint mean) + float32(max(S, 0)), S at the coarse cell of the native pixel "
                            "holding the H3 centre (production scatter recipe evaluated at the centre)"),
            })
        if self.near == "own-block":
            description.update({"id": NEAR_RECIPE_ID, "combine": NEAR_COMBINE, "nearField": NEAR_FIELD_RULE})
        return description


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


# Near-field term (one per-cell helper shared by the station and tile paths) ----------------------

def block_of(grid, row, col):
    """(cy, cx, row0, row1, col0, col1): the clamped coarse cell of a native pixel and its aligned s x s block.
    The block lies inside the raster and never wraps longitude."""
    cy, cx = grid.coarse_of(row, col)
    s = grid.stride
    return cy, cx, cy * s, cy * s + s, cx * s, cx * s + s


def block_pixel_centres(grid, row0, row1, col0, col1):
    """float64 (lat, lon) of the block's pixel centres, flattened in ascending (row, column) order."""
    rows = np.repeat(np.arange(row0, row1, dtype=np.int64), col1 - col0)
    cols = np.tile(np.arange(col0, col1, dtype=np.int64), row1 - row0)
    return pixel_centres(grid, rows, cols)


def near_field(block_values, block_lats, block_lons, lat, lon, recipe):
    """N at one H3 centre from its block's flattened (s*s,) values and pixel centres in ascending
    (row, column) order: sum of K(d_p) * max(v_p, 0), one element at a time in float64, over s^2.

    Both evaluation paths call this with arrays of the same shape and values, so N is identical."""
    distances = geodesic_km(lat, lon, np.asarray(block_lats, dtype=np.float64), np.asarray(block_lons, dtype=np.float64))
    values = np.maximum(np.asarray(block_values, dtype=np.float64), 0.0)
    products = recipe.kernel_at(distances) * values
    total = 0.0
    for product in products.tolist():
        total += product
    return total / float(recipe.stride * recipe.stride)


def station_near_field(raster, grid, recipe, lat, lon):
    """N at one H3 centre by the station path (reads the block; non-finite or nodata input fails closed)."""
    row, col = grid.pixel_of(lat, lon)
    _, _, row0, row1, col0, col1 = block_of(grid, row, col)
    values = read_native(raster, grid, row0, row1, col0, col1).reshape(-1)
    lats, lons = block_pixel_centres(grid, row0, row1, col0, col1)
    return near_field(values, lats, lons, lat, lon, recipe)


# Footprint primitives (shared definitions; the station and tile paths assemble them separately) ----

def footprint_columns(grid):
    """Number of columns in the unique footprint pixel set (cw * s on a periodic grid)."""
    return grid.cw * grid.stride if grid.periodic else grid.width


def unwrap_columns(grid, columns):
    """Raster column of each unwrapped column index, or -1 where no footprint pixel exists."""
    columns = np.asarray(columns, dtype=np.int64)
    width = footprint_columns(grid)
    if grid.periodic:
        return columns % width
    return np.where((columns >= 0) & (columns < width), columns, -1)


def pixel_centres(grid, rows, cols):
    """float64 (lat, lon) of native pixel centres; the one formula both paths use."""
    rows = np.asarray(rows, dtype=np.float64)
    cols = np.asarray(cols, dtype=np.float64)
    return grid.top + (rows + 0.5) * grid.e, grid.left + (cols + 0.5) * grid.a


def row_weight(grid, row):
    """Spherical area weight of a native pixel row: sin(north edge) - sin(south edge) (Python float)."""
    return math.sin(math.radians(grid.top + row * grid.e)) - math.sin(math.radians(grid.top + (row + 1) * grid.e))


def cells_of_pixels(lats, lons):
    """H3 res-8 cell (unsigned int) holding each pixel centre."""
    return np.fromiter((h3i.latlng_to_cell(a, b, H3_RESOLUTION) for a, b in zip(lats.tolist(), lons.tolist())),
                       dtype=np.uint64, count=len(lats))


def cell_pixel_box(grid, cell):
    """Half-open (row0, row1, col0, col1) box, columns unwrapped around the centre, holding every pixel
    whose centre can lie in the cell (boundary vertex extent plus one pixel each side)."""
    lat, lon = h3i.cell_to_latlng(int(cell))
    boundary = h3i.cell_to_boundary(int(cell))
    lats = [p[0] for p in boundary]
    offsets = [((p[1] - lon + 180.0) % 360.0) - 180.0 for p in boundary]
    row0 = math.floor((max(lats) - grid.top) / grid.e) - 1
    row1 = math.floor((min(lats) - grid.top) / grid.e) + 2
    col0 = math.floor((lon + min(offsets) - grid.left) / grid.a) - 1
    col1 = math.floor((lon + max(offsets) - grid.left) / grid.a) + 2
    return row0, row1, col0, col1


def read_unwrapped(raster, grid, row0, row1, col0, col1):
    """float32 max(v, 0) for rows [row0, row1) and unwrapped columns [col0, col1), with a validity mask.
    Rows outside the raster and columns outside the footprint pixel set are invalid and read as 0."""
    values = np.zeros((row1 - row0, col1 - col0), dtype=np.float32)
    valid = np.zeros(values.shape, dtype=bool)
    r0, r1 = max(row0, 0), min(row1, grid.height)
    if r1 <= r0 or col1 <= col0:
        return values, valid
    raster_cols = unwrap_columns(grid, np.arange(col0, col1))
    present = raster_cols >= 0
    positions = np.flatnonzero(present)
    if not len(positions):
        return values, valid
    sources = raster_cols[positions]
    runs = np.split(np.arange(len(positions)), np.flatnonzero((np.diff(sources) != 1) | (np.diff(positions) != 1)) + 1)
    for run in runs:
        start, stop = int(sources[run[0]]), int(sources[run[-1]]) + 1
        block = read_native(raster, grid, r0, r1, start, stop)
        values[r0 - row0:r1 - row0, positions[run[0]]:positions[run[-1]] + 1] = np.maximum(block, np.float32(0))
        valid[r0 - row0:r1 - row0, positions[run[0]]:positions[run[-1]] + 1] = True
    return values, valid


def centre_direct(raster, grid, row, col):
    """The v1 direct term: max(v, 0) at the native pixel holding the centre."""
    return np.maximum(read_native(raster, grid, row, row + 1, col, col + 1)[0, 0], np.float32(0))


def station_footprint(raster, grid, cell):
    """Footprint direct term of one cell by a plain loop (the station path): (float32 mean or None, pixel count)."""
    row0, row1, col0, col1 = cell_pixel_box(grid, cell)
    values, valid = read_unwrapped(raster, grid, row0, row1, col0, col1)
    raster_cols = unwrap_columns(grid, np.arange(col0, col1))
    members = []
    for i in range(row1 - row0):
        for j in range(col1 - col0):
            if not valid[i, j]:
                continue
            row, col = row0 + i, int(raster_cols[j])
            lat, lon = pixel_centres(grid, row, col)
            if h3i.latlng_to_cell(float(lat), float(lon), H3_RESOLUTION) == int(cell):
                members.append((row, col, float(values[i, j])))
    if not members:
        return None, 0
    total = weight = 0.0
    for row, col, value in sorted(members):
        w = row_weight(grid, row)
        total += value * w
        weight += w
    return np.float32(total / weight), len(members)


def station_field(raster, grid, recipe, lat, lon, kernel64=None):
    """Radiance and r at one H3 centre: (row, col, float32 radiance, float32 r).

    With the footprint-mean rule the cell is the res-8 cell holding (lat, lon); pass its centre."""
    row, col = grid.pixel_of(lat, lon)
    if not (0 <= row < grid.height and 0 <= col < grid.width):
        raise ValueError("Centre is outside the raster")
    cy, cx = grid.coarse_of(row, col)
    scatter = station_scatter(raster, grid, recipe, cy, cx, kernel64)
    if recipe.near == "own-block":
        scatter = scatter + station_near_field(raster, grid, recipe, lat, lon)
    direct = None
    if recipe.direct == "footprint-mean":
        direct, _ = station_footprint(raster, grid, h3i.latlng_to_cell(lat, lon, H3_RESOLUTION))
    if direct is None:
        direct = read_native(raster, grid, row, row + 1, col, col + 1)[0, 0]
    radiance = combine(direct, scatter)
    return row, col, np.float32(radiance), np.float32(ratio32(radiance))


def window_crosses_antimeridian(grid, recipe, cx):
    return grid.periodic and (cx - recipe.radius < 0 or cx + recipe.radius >= grid.cw)
