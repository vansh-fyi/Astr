const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { writeFileSync } = require('node:fs');

test('Cloud info icon grouping uses library symbol', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/core/design/astr_widgets_test.dart',
    '--plain-name', 'cloud info icon groups the message and separates Retry',
    '--reporter', 'expanded'], { encoding: 'utf8' });
  writeFileSync('/tmp/10-01-info-red-widget.log', result.stdout + result.stderr);
  assert.match(result.stdout, /Actual:.*Found 0 widgets/s,
    'RED must be the intended widget assertion, not a fixture or compiler failure');
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
