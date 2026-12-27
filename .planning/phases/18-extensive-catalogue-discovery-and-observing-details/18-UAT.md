---
status: testing
phase: 18-extensive-catalogue-discovery-and-observing-details
source: [18-VERIFICATION.md, 18-POST-UAT-CHANGES.md]
started: 2026-12-26T06:00:00Z
updated: 2026-12-27T00:00:00Z
---

## Current Test

number: 1
name: Objects and detail screens look and behave as left by the owner (see 18-POST-UAT-CHANGES.md and 18-UI-SPEC.md amendments)
expected: |
  The Objects screen, the object-detail page and the satellite page match the post-UAT record; nothing was restyled back
awaiting: user response

## Tests

### 1. The owner's fixed UI still matches (read 18-POST-UAT-CHANGES.md first; do not "restore" anything it lists)
expected: Objects: title Celestial Objects, tabs under the field and hidden while it is focused or typed in, Recents unlabelled on focus, verdict pill at the end of each row (no Mag pill), glyph in search results and picture in lists, spinner then rows or "No results found". Detail: centred identity, Brightness card with the verdict pill or the info button and toast, Show on Sky Map only where the Map holds the object, one shared satellite page, comet position from JPL.
result: [pending]

### 2. Live discovery across the declared online corpus (C/2025 R3, a PANSTARRS list, an obscure Gaia ID, a SATCAT record, a Sesame answer)
expected: A name is asked of every service in the background and its results appear in the same list; a designation goes to its one service; an outage reads "Couldn't search right now" or "No connection", never "No results found"; Sesame may be unavailable while CDS redirects it
result: [pending]

### 3. TalkBack, VoiceOver, hardware keyboard, 320 wide at 200% text, Red Mode on a device
expected: The new Objects and detail screens are spoken once and correctly (rows, the Brightness info button, the verdict pill), Search key submits, focus order is sane, no overflow at 320 wide and 200% text, verdict tints legible in Red Mode by their words
result: [pending]

### 4. The shared satellite page (owner-reworked and approved 2026-12-27)
expected: Identity, Show on Sky Map, Position readouts, the ground-track card ("Passing over the ... ocean" or "Above lat, lon"), the Visibility graph, and for the ISS passes and orbit details; a missing position shows `--:--`, no orbit-status message
result: [pending]

## Summary

total: 4
passed: 0
issues: 0
pending: 4
skipped: 0
blocked: 0

## Gaps

