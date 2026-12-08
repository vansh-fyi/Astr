const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', file,
  '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8'});
const lifecycle = 'test/features/context/observer_lifecycle_test.dart';
test('Genuine return at exactly five minutes resets manual time and place', () => {
  const result = run(lifecycle, 'exactly 5:00 away resets place and time to current');
  assert.match(result.stdout, /exactly 5:00 away resets place and time to current/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('A 4:59.999 return preserves the manual selection', () => {
  const result = run(lifecycle, '4:59.999 away preserves the manual place and date');
  assert.match(result.stdout, /4:59\.999 away preserves/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('A foreground return advances current-time mode', () => {
  const result = run(lifecycle, 'a return advances current-time mode without new ownership');
  assert.match(result.stdout, /a return advances current-time mode/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
