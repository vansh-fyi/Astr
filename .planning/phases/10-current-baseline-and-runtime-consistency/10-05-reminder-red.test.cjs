const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', file,
  '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8'});
const reminder = 'test/features/context/gps_reminder_test.dart';
test('Understood allows exactly one reminder at ten minutes while GPS stays off', () => {
  const result = run(reminder, 'Understood: none before ten minutes, one at ten if still off');
  assert.match(result.stdout, /Understood: none before ten minutes, one at ten if still off/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Ignore survives a reconstructed controller and store', () => {
  const result = run(reminder, 'Ignore persists across a reconstructed controller and store');
  assert.match(result.stdout, /Ignore persists across a reconstructed controller and store/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('An explicit current-location attempt clears the durable Ignore', () => {
  const result = run(reminder, 'an explicit current-location attempt clears Ignore');
  assert.match(result.stdout, /an explicit current-location attempt clears Ignore/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
