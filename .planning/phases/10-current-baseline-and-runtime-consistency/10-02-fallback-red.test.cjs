const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
test('Explicit location retry preserves manual observing date', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/features/context/astr_context_test.dart', '--plain-name',
    'clock advances current mode, keeps manual time during explicit location retry',
    '--reporter', 'expanded'], { encoding: 'utf8' });
  assert.match(result.stdout, /Explicit location retry must preserve the selected manual date/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
