"""Airless Sun and Moon altitudes for ground-reading filters.

Orbital elements and lunar perturbations follow Paul Schlyter, sections 4–11:
https://stjarnhimlen.se/comp/ppcomp.html. Sidereal angle uses the Greenwich
mean sidereal time polynomial (Meeus, Astronomical Algorithms, chapter 12).
This is a screening model for the acquisition window, checked against Horizons.
"""

import math


def _sin(angle):
    return math.sin(math.radians(angle))


def _cos(angle):
    return math.cos(math.radians(angle))


def _true_anomaly(mean_anomaly, eccentricity):
    mean = math.radians(mean_anomaly % 360)
    anomaly = mean
    for _ in range(5):
        anomaly -= (
            anomaly - eccentricity * math.sin(anomaly) - mean
        ) / (1 - eccentricity * math.cos(anomaly))
    x = math.cos(anomaly) - eccentricity
    y = math.sqrt(1 - eccentricity**2) * math.sin(anomaly)
    return math.degrees(math.atan2(y, x)), math.hypot(x, y)


def _positions(days):
    sun_perihelion = 282.9404 + 4.70935e-5 * days
    sun_mean = 356.0470 + 0.9856002585 * days
    sun_true, _ = _true_anomaly(sun_mean, 0.016709 - 1.151e-9 * days)
    sun_longitude = sun_true + sun_perihelion

    node = 125.1228 - 0.0529538083 * days
    periapsis = 318.0634 + 0.1643573223 * days
    moon_mean = 115.3654 + 13.0649929509 * days
    inclination = 5.1454
    moon_true, moon_radius = _true_anomaly(moon_mean, 0.054900)
    argument = moon_true + periapsis
    x = _cos(node) * _cos(argument) - _sin(node) * _sin(argument) * _cos(inclination)
    y = _sin(node) * _cos(argument) + _cos(node) * _sin(argument) * _cos(inclination)
    z = _sin(argument) * _sin(inclination)
    longitude = math.degrees(math.atan2(y, x))
    latitude = math.degrees(math.atan2(z, math.hypot(x, y)))
    distance = 60.2666 * moon_radius
    mean_longitude = moon_mean + periapsis + node
    elongation = mean_longitude - (sun_mean + sun_perihelion)
    latitude_argument = mean_longitude - node
    longitude += (
        -1.274 * _sin(moon_mean - 2 * elongation) + .658 * _sin(2 * elongation)
        - .186 * _sin(sun_mean) - .059 * _sin(2 * moon_mean - 2 * elongation)
        - .057 * _sin(moon_mean - 2 * elongation + sun_mean)
        + .053 * _sin(moon_mean + 2 * elongation)
        + .046 * _sin(2 * elongation - sun_mean) + .041 * _sin(moon_mean - sun_mean)
        - .035 * _sin(elongation) - .031 * _sin(moon_mean + sun_mean)
        - .015 * _sin(2 * latitude_argument - 2 * elongation)
        + .011 * _sin(moon_mean - 4 * elongation)
    )
    latitude += (
        -.173 * _sin(latitude_argument - 2 * elongation)
        - .055 * _sin(moon_mean - latitude_argument - 2 * elongation)
        - .046 * _sin(moon_mean + latitude_argument - 2 * elongation)
        + .033 * _sin(latitude_argument + 2 * elongation)
        + .017 * _sin(2 * moon_mean + latitude_argument)
    )
    distance += -.58 * _cos(moon_mean - 2 * elongation) - .46 * _cos(2 * elongation)
    return sun_longitude, (longitude, latitude, distance)


def _equatorial(longitude, latitude, distance, obliquity):
    x = distance * _cos(longitude) * _cos(latitude)
    y = distance * _sin(longitude) * _cos(latitude)
    z = distance * _sin(latitude)
    return x, y * _cos(obliquity) - z * _sin(obliquity), y * _sin(obliquity) + z * _cos(obliquity)


def altitudes(utc, lat, lon):
    """Return (Sun, Moon) geometric altitude in degrees for an aware UTC time."""
    if utc.tzinfo is None or not -90 <= lat <= 90 or not -180 <= lon <= 180:
        raise ValueError("Altitude requires time zone and valid geodetic coordinates")
    julian = utc.timestamp() / 86400 + 2440587.5
    since_j2000 = julian - 2451545
    centuries = since_j2000 / 36525
    sidereal = (280.46061837 + 360.98564736629 * since_j2000 + .000387933 * centuries**2 + lon) % 360
    days = julian - 2451543.5
    obliquity = 23.4393 - 3.563e-7 * days
    sun_longitude, moon = _positions(days)
    sun = _equatorial(sun_longitude, 0, 1, obliquity)
    moon = _equatorial(*moon, obliquity)
    east_to_zenith = (_cos(lat) * _cos(sidereal), _cos(lat) * _sin(sidereal), _sin(lat))

    # Geodetic observer vector in Earth equatorial radii for lunar parallax.
    eccentricity_sq = .00669437999014
    radius = 1 / math.sqrt(1 - eccentricity_sq * _sin(lat)**2)
    observer = (
        radius * east_to_zenith[0],
        radius * east_to_zenith[1],
        radius * (1 - eccentricity_sq) * east_to_zenith[2],
    )
    topocentric_moon = tuple(body - site for body, site in zip(moon, observer, strict=True))

    def altitude(vector):
        sine = sum(body * normal for body, normal in zip(vector, east_to_zenith, strict=True)) / math.hypot(*vector)
        return math.degrees(math.asin(max(-1, min(1, sine))))

    return altitude(sun), altitude(topocentric_moon)
