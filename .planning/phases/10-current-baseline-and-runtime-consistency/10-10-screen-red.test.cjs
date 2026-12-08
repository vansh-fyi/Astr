// RED for 10-10 Task 2: the new Forecast screen tests run in the main tree at
// HEAD 2c05562 with no stubs: the committed screen still reads the
// forecastListProvider compatibility adapter (fully rated nights only, one
// loading or error status for the whole list).
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const ROOT = '/Users/hp/Desktop/Work/Repositories/Astr';
const FILE = 'test/features/forecast/presentation/forecast_screen_test.dart';
const run = (name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  FILE, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: ROOT});
const TARGETS = [
  "each rating is named beside its bars",
  "a new place shows its own nights loading in the first frame, never the previous ratings",
  "a new date starts the list at that night in the first frame",
  "a weather outage keeps the Moon, explains each missing rating and offers one local Retry",
  "unsupported nights keep their astronomy, offer no Retry and leave the date selected",
  "200% text on a narrow screen keeps every reason readable without overflow"
];
for (const name of TARGETS) {
  test(`forecast screen: ${name}`, () => {
    const result = run(name);
    assert.match(result.stdout, new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });
}
