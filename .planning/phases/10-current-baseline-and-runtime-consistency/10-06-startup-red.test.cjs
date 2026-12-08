const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (name) => spawnSync('flutter', ['test', '--no-pub',
  'test/core/design/astr_screen_test.dart', '--plain-name', name, '--reporter', 'expanded'],
  {encoding: 'utf8'});
test('Startup draws the actual logo and wordmark over the extinction sky', () => {
  const result = run('the actual logo and the Astr wordmark sit over the extinction sky');
  assert.match(result.stdout, /the actual logo and the Astr wordmark sit over the extinction sky/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Startup replaces the busy status with the shared error status and Retry', () => {
  const result = run('a critical failure replaces the busy status with the shared error status and Retry');
  assert.match(result.stdout, /a critical failure replaces the busy status/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Startup scrolls at 200% text on a short screen', () => {
  const result = run('a short screen at 200% text scrolls to the full message instead of clipping');
  assert.match(result.stdout, /a short screen at 200% text scrolls/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
