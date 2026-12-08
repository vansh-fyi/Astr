const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { writeFileSync } = require('node:fs');

test('Cloud Retry preserves inline layout', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/core/design/astr_widgets_test.dart',
    '--plain-name', 'cloud Retry stays inline without adding row height',
    '--reporter', 'expanded'], { encoding: 'utf8' });
  writeFileSync('/tmp/10-01-inline-red-widget.log', result.stdout + result.stderr);
  assert.match(result.stdout, /inline Retry must not enlarge the cloud bar/,
    'RED must be the intended widget assertion, not a fixture or compiler failure');
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
