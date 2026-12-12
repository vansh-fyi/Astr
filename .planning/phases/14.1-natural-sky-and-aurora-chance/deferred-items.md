# Deferred items, phase 14.1

Out-of-scope findings logged by executors. Not fixed in the plan that found them.

| Found in | Item | Why deferred |
|----------|------|--------------|
| 14.1-01 | `flutter analyze` reports `directives_ordering` (info) at `test/features/dashboard/domain/logic/sky_verdict_test.dart:5`. The file is untouched by this phase's changes, so the finding predates them. | Not caused by the plan's changes. Plan 14.1-01's analyze verify line is written as "non-zero exit fails", so it stays red until this one import order is fixed. |
