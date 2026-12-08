const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (name) => spawnSync('flutter', ['test', '--no-pub',
  'test/features/context/observer_lifecycle_test.dart', '--plain-name', name,
  '--reporter', 'expanded'], {encoding: 'utf8'});
test('The date picker held beyond five minutes keeps the manual selection', () => {
  const result = run('the date picker held beyond five minutes keeps the manual selection');
  assert.match(result.stdout, /the date picker held beyond five minutes/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('A lease released while away still marks that interval', () => {
  const result = run('a lease released while away still marks that interval');
  assert.match(result.stdout, /a lease released while away/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('A permission prompt held beyond five minutes preserves the manual selection', () => {
  const result = run('a prompt held beyond five minutes preserves the manual selection');
  assert.match(result.stdout, /a prompt held beyond five minutes/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
