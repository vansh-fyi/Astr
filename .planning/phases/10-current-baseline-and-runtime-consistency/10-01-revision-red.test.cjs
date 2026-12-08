const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { writeFileSync } = require('node:fs');

test('Home cloud Retry invokes weather refresh', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/features/dashboard/presentation/widgets/conditions_card_test.dart',
    '--plain-name', 'cloud Retry calls weather refresh and reveals recovered measurement',
    '--reporter', 'expanded'], { encoding: 'utf8' });
  writeFileSync('/tmp/10-01-revision-red-widget.log', result.stdout + result.stderr);
  assert.match(result.stdout, /Actual:.*Found 0 widgets/s,
    'RED must be the intended widget assertion, not a fixture or compiler failure');
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
