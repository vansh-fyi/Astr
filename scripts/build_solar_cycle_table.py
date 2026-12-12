#!/usr/bin/env python3
"""RED placeholder: the builder has no behaviour yet."""

SOURCE_URL = "https://services.swpc.noaa.gov/json/solar-cycle/predicted-solar-cycle.json"
MIN_MONTHS_AHEAD = 12
F107_MIN = 50
F107_MAX = 400


class TableError(Exception):
    pass


def build_table(raw, release_date):
    return {}


def render(table):
    return ""


def fetch(url, get=None):
    return b""


def check_asset(path, today=None):
    return []


def main(argv=None, get=None):
    return 0
