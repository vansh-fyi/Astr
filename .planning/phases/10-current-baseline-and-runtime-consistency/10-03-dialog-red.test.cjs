const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
test('Dialog heading preserves the s2 hierarchy', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/core/design/astr_feedback_test.dart', '--plain-name',
    'recovery dialog uses the readable s2 heading', '--reporter', 'expanded'],
    {encoding: 'utf8'});
  assert.match(result.stdout, /Expected: TextStyle/);
  assert.match(result.stdout, /recovery dialog uses the readable s2 heading/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
