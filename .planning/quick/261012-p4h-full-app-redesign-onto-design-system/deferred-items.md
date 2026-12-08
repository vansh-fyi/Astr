# Deferred items (out of scope for the plan that found them)

## Found in plan 02

- `flutter analyze lib/core/design` reports 5 infos in token files that plan 02 did not touch (unchanged since before 110e946):
  - `astr_gradients.dart:9:45` comment_references
  - `astr_gradients.dart:79:15` avoid_redundant_argument_values
  - `astr_opacity.dart:12:28` and `:35:31` prefer_int_literals
  - `astr_type.dart:53:42` noop_primitive_operations
  The plan's verification line "flutter analyze lib/core/design reports no issues" cannot hold until these are fixed website-first in `website/content/flutter/` and mirrored (the opacity file holds the ladder constants, so any edit there needs care: a format-only change, never a value change). The files plan 02 changed (`astr_glass.dart`, `astr_widgets.dart`) are analyser-clean.
