const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { writeFileSync } = require('node:fs');

test('Home cloud selection race passes the Flutter widget assertion', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/features/dashboard/presentation/widgets/conditions_card_test.dart',
    '--plain-name', 'new observer hides old cloud in the first frame and rejects late A',
    '--reporter', 'expanded'], { encoding: 'utf8' });
  writeFileSync('/tmp/10-01-red-widget.log', result.stdout + result.stderr);
  assert.match(result.stdout, /B must not inherit A cloud/,
    'RED must be the intended widget assertion, not a fixture or compiler failure');
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
