"""Stub for the RED commit of plan 14.1-16: every behaviour is explicitly unimplemented."""

from collections import namedtuple

from natural_inputs import batch_groups, load_aod, parse_flux  # noqa: F401

MAX_REQUESTS_PER_API = 0
MAX_REQUESTS_TOTAL = 0
SPACING_SECONDS = 0.0
EXCLUSION_ORDER = ()
Resolution = namedtuple("Resolution", "zone r rSource reason")
Paths = namedtuple("Paths", "raw_dir ground_csv ground_inputs zones_bin cache_dir out_dir")


class CapExceeded(Exception):
    pass


class RunError(Exception):
    pass


def _todo(*args, **kwargs):
    raise NotImplementedError("stub")


class RequestCounter:
    def __init__(self, *args, **kwargs):
        _todo()


class Pacer:
    def __init__(self, *args, **kwargs):
        _todo()


class Release:
    def __init__(self, *args, **kwargs):
        _todo()


parse_report = select_set_b = take = location_units = choose_target = check_against_prereg = _todo
weather_url = load_weather = trailing_flux = moon_illumination = release_r = startup_guard = _todo
check_host = fetch = first_code = run = check_outputs = main = _todo
