const { test } = require('node:test');
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { writeFileSync } = require('node:fs');
test('Platform check failure returns typed location unavailability', () => {
  const result = spawnSync('flutter', ['test', '--no-pub',
    'test/core/services/device_location_service_test.dart', '--plain-name',
    'platform service-check failure is returned as unavailable',
    '--reporter', 'expanded'], { encoding: 'utf8' });
  writeFileSync('/tmp/10-02-platform-red.log', result.stdout + result.stderr);
  assert.match(result.stdout, /Unexpected platform failure must be a typed unavailable result/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
