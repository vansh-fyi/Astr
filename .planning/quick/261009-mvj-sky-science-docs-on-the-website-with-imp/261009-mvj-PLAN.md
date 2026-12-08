# Quick 261009-mvj: Sky science docs on the website, implementation pulled from source

Owner: "I want all of it in the website so we pull the implementation directly from what is documented."

Design:
- A manifest of repo files is copied verbatim into website/content/source (works on a deploy that only has website/);
  check-docs fails if a copy differs from its original, so shown code cannot drift.
- Pages show real source: whole reference files, or excerpts picked by symbol name (python/js/dart), never retyped.
- TS ports of the zone and sky models compute every table on the pages and are asserted against the same test vectors
  that Python and Dart pass, at build time.
- Two interactive calculators run the TS ports.
- New nav group "Sky science": overview, zone scale, light pollution data, sky brightness, sky states,
  weather and clouds, planets and the sky, graphs, offline.
- Update AGENTS.md scope and rules; update check-docs.

Executed inline by the orchestrator; commit explicit paths inside website/ only (per website/AGENTS.md).
