const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (name) => spawnSync('flutter', ['test', '--no-pub',
  'test/features/dashboard/presentation/pages/home_screen_test.dart', '--plain-name', name, '--reporter', 'expanded'],
  {encoding: 'utf8'});
test('Home shows no launch toast after a GPS timeout', () => {
  const result = run('a LaunchTimeout launch shows no recovery toast');
  assert.match(result.stdout, /a LaunchTimeout launch shows no recovery toast/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Home shows no launch toast when services are off', () => {
  const result = run('a LaunchServiceDisabled launch shows no recovery toast');
  assert.match(result.stdout, /a LaunchServiceDisabled launch shows no recovery toast/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
