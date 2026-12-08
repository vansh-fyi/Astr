const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (name) => spawnSync('flutter', ['test', '--no-pub',
  'test/app/bootstrap_test.dart', '--plain-name', name, '--reporter', 'expanded'],
  {encoding: 'utf8'});
test('Bootstrap storage failure replaces busy with the shared Retry', () => {
  const result = run('an injected storage failure replaces the busy state with the shared Retry');
  assert.match(result.stdout, /an injected storage failure replaces the busy state/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Bootstrap retry reruns only unfinished required work', () => {
  const result = run('retry reruns only unfinished required work, never optional work');
  assert.match(result.stdout, /retry reruns only unfinished required work/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Bootstrap optional failure never blocks readiness', () => {
  const result = run('an optional failure is recorded and never blocks readiness');
  assert.match(result.stdout, /an optional failure is recorded/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
