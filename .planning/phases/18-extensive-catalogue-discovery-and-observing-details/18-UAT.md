---
status: complete
phase: 18-extensive-catalogue-discovery-and-observing-details
source: [18-VERIFICATION.md, 18-POST-UAT-CHANGES.md]
started: 2026-12-26T06:00:00Z
updated: 2026-12-27T19:06:22.757Z
---

## Current Test

[testing complete]

## Tests

### 1. The owner's fixed UI still matches (read 18-POST-UAT-CHANGES.md first; do not "restore" anything it lists)
expected: Objects: title Celestial Objects, tabs under the field and hidden while it is focused or typed in, Recents unlabelled on focus, verdict pill at the end of each row (no Mag pill), glyph in search results and picture in lists, spinner then rows or "No results found". Detail: centred identity, Brightness card with the verdict pill or the info button and toast, Show on Sky Map only where the Map holds the object, one shared satellite page, comet position from JPL.
result: pass
note: "Owner confirmed: design changes to the objects pages are done and final; they look and work fine now."

### 2. Live discovery across the declared online corpus (C/2025 R3, a PANSTARRS list, an obscure Gaia ID, a SATCAT record, a Sesame answer)
expected: A name is asked of every service in the background and its results appear in the same list; a designation goes to its one service; an outage reads "Couldn't search right now" or "No connection", never "No results found"; Sesame may be unavailable while CDS redirects it
result: pass
note: "Owner: the earlier 3-item list was removed (it should have been extracted); search now shows a simple loader and results. Accepted as the final behaviour.""

### 3. TalkBack, VoiceOver, hardware keyboard, 320 wide at 200% text, Red Mode on a device
expected: The new Objects and detail screens are spoken once and correctly (rows, the Brightness info button, the verdict pill), Search key submits, focus order is sane, no overflow at 320 wide and 200% text, verdict tints legible in Red Mode by their words
result: pass

### 4. The shared satellite page (owner-reworked and approved 2026-12-27)
expected: Identity, Show on Sky Map, Position readouts, the ground-track card ("Passing over the ... ocean" or "Above lat, lon"), the Visibility graph, and for the ISS passes and orbit details; a missing position shows `--:--`, no orbit-status message
result: pass

## Summary

total: 4
passed: 4
issues: 0
pending: 0
skipped: 0
blocked: 0

## Gaps

