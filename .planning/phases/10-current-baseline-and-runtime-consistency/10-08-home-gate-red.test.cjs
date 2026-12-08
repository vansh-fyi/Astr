// RED for 10-08 Task 3: the new Home hero tests run in the working tree while
// lib/ is identical to HEAD (Home still reads the legacy verdict envelope).
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  file, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8'});
const HERO = 'test/features/dashboard/presentation/widgets/home_sky_hero_test.dart';
test('home hero: unsupported weather offers no futile Retry and says so', () => {
  const name = 'unsupported weather keeps the selection and offers no futile Retry';
  const result = run(HERO, name);
  assert.match(result.stdout, new RegExp(name));
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('home hero: Retry is local, deduplicated and quiet on recovery', () => {
  const name = 'Retry reaches each recoverable owner once, is disabled while busy, and recovery is quiet';
  const result = run(HERO, name);
  assert.match(result.stdout, /Retry reaches each recoverable owner once/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('home hero: missing zone coverage names the input', () => {
  const name = 'missing zone coverage withholds the verdict, never as a pristine sky, with no Retry';
  const result = run(HERO, name);
  assert.match(result.stdout, /missing zone coverage withholds the verdict/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
