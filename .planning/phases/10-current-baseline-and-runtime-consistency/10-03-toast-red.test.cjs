const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (name) => spawnSync('flutter', ['test', '--no-pub',
  'test/core/design/astr_feedback_test.dart', '--plain-name', name, '--reporter', 'expanded'],
  {encoding: 'utf8'});
test('Toast renders no shell for an empty message', () => {
  const result = run('an empty message shows no toast shell');
  assert.match(result.stdout, /an empty message shows no toast shell/);
  assert.match(result.stdout, /Found 1 widget with type "AstrToast"/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Toast wraps long factual text without truncation', () => {
  const result = run('long factual text wraps completely inside the measure at 200% text');
  assert.match(result.stdout, /long factual text wraps completely/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Toast exposes manual dismissal to assistive technology', () => {
  const result = run('assistive technology can dismiss the announced toast');
  assert.match(result.stdout, /missing actions: \[tap\]/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
