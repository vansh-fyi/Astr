#!/bin/sh
# Downloads the unmodified JPL DE442s planetary kernel the app bundles as an
# asset, and verifies it against the pinned SHA-256. The file stays out of git
# (32,701,440 bytes); NAIF permits redistributing unmodified kernels (NOTICE).
#   sh scripts/ephemeris/fetch_app_kernel.sh
set -eu
URL="https://naif.jpl.nasa.gov/pub/naif/generic_kernels/spk/planets/de442s.bsp"
SHA="54d97562a5b094d298b1b8eafa5a2e17e3e010ce85e1a366d07f003ad159323c"
DEST="$(dirname "$0")/../../assets/ephemeris/de442s.bsp"
mkdir -p "$(dirname "$DEST")"
if [ -f "$DEST" ] && [ "$(shasum -a 256 "$DEST" | cut -d' ' -f1)" = "$SHA" ]; then
  echo "de442s.bsp already present and verified"
  exit 0
fi
TMP="$DEST.part"
curl --fail --location --silent --show-error "$URL" -o "$TMP"
ACTUAL="$(shasum -a 256 "$TMP" | cut -d' ' -f1)"
if [ "$ACTUAL" != "$SHA" ]; then
  rm -f "$TMP"
  echo "de442s.bsp hash mismatch: got $ACTUAL" >&2
  exit 1
fi
mv "$TMP" "$DEST"
echo "de442s.bsp fetched and verified"
