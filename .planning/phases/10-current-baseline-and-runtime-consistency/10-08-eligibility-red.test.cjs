// RED for 10-08 Task 1: the new tests run in a copy of HEAD (/tmp/astr10-08-red)
// whose lib files are HEAD's, plus compile stubs that keep HEAD semantics.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  file, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: '/tmp/astr10-08-red'});
test('weather: a non-finite selected hour is withheld, not reported', () => {
  const name = 'a non-finite cloud value for the selected hour is withheld, not reported';
  const result = run('test/features/dashboard/presentation/providers/weather_provider_test.dart', name);
  assert.match(result.stdout, new RegExp(name));
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('sky verdict: the A verdict never shows under B', () => {
  const name = 'the A verdict never shows under B; B is pending in the same frame';
  const result = run('test/features/dashboard/presentation/providers/sky_verdict_provider_test.dart', name);
  assert.match(result.stdout, /the A verdict never shows under B/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('zone: a state settled for A is pending for B', () => {
  const name = 'a state settled for A is pending for B, never used as B';
  const result = run('test/features/dashboard/presentation/providers/visibility_race_test.dart', name);
  assert.match(result.stdout, new RegExp(name));
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
