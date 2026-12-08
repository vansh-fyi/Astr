// RED for 10-08 Task 2: the new tests run in a copy of HEAD (/tmp/astr10-08-red)
// whose design files are HEAD's, with stub parameters that are accepted and ignored.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  file, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: '/tmp/astr10-08-red'});
test('status: a busy Retry is disabled and cannot submit twice', () => {
  const name = 'a busy Retry is disabled, announces progress and cannot submit twice';
  const result = run('test/core/design/astr_feedback_test.dart', name);
  assert.match(result.stdout, new RegExp(name));
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('hero: Retry runs once and is disabled while busy', () => {
  const name = 'Retry runs once; while busy it is disabled and announces progress';
  const result = run('test/core/design/astr_widgets_test.dart', name);
  assert.match(result.stdout, /Retry runs once; while busy it is disabled/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('home hero: a usable stale verdict shows no badge', () => {
  const name = 'a usable verdict from stale inputs stays quiet: no badge (D-10)';
  const result = run('test/features/dashboard/presentation/widgets/home_sky_hero_test.dart', name);
  assert.match(result.stdout, /a usable verdict from stale inputs stays quiet/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
