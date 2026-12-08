// RED for 10-09 Task 2: the new sheet and graph tests run in /tmp/astr10-09-red,
// a copy of HEAD ab34609 lib/ plus compile stubs that keep HEAD semantics
// (ConditionsGraph accepts a location and ignores it, and its timeLabels
// formats the instants' own fields as the HEAD painter does; HourlyForecastList
// accepts a location and a start time and ignores both).
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const RED = '/tmp/astr10-09-red';
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  file, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: RED});
const W = 'test/features/dashboard/presentation/widgets/';
const SHEET = W + 'atmospherics_sheet_test.dart';
const CEL = W + 'celestial_detail_sheet_test.dart';
const GRAPH = W + 'conditions_graph_test.dart';
const HOURS = W + 'hourly_forecast_list_test.dart';
for (const [file, name] of [
  [SHEET, 'an open sheet drops the previous place in its first frame and rejects the late reply'],
  [SHEET, 'a weather outage keeps the astronomy, the graph and a local Retry'],
  [SHEET, 'darkness without the Moon position is unavailable, never a moonless sky'],
  [CEL, 'the sky events read in the observed place time zone'],
  [CEL, 'a pending sky is four loading cells, never --:--'],
  [GRAPH, 'time labels read in the observed place time zone, not the phone'],
  [HOURS, 'hours read in the observed place time zone, from the selected time'],
]) {
  test(`sheets: ${name}`, () => {
    const result = run(file, name);
    assert.match(result.stdout, new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });
}
