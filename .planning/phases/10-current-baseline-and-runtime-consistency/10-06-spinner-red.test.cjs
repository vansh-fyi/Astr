const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (name) => spawnSync('flutter', ['test', '--no-pub',
  'test/core/design/astr_widgets_test.dart', '--plain-name', name, '--reporter', 'expanded'],
  {encoding: 'utf8'});
test('Spinner ring is the accent by default', () => {
  const result = run('the ring is the default, drawn in the accent with an f2 stroke');
  assert.match(result.stdout, /the ring is the default, drawn in the accent/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Spinner star is a 21 accent star turning once a second', () => {
  const result = run('the star is a 21 accent star turning once a second');
  assert.match(result.stdout, /the star is a 21 accent star turning once a second/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Spinner star holds still under reduced motion', () => {
  const result = run('the star holds still and stays named Loading under reduced motion');
  assert.match(result.stdout, /the star holds still/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
