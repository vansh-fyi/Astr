const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', file,
  '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8'});
const host = 'test/features/context/presentation/widgets/gps_recovery_host_test.dart';
test('Disabled services show one shared GPS-off dialog with Ignore then Understood', () => {
  const result = run(host, 'one GPS-off dialog with the documented copy and Ignore then Understood');
  assert.match(result.stdout, /one GPS-off dialog with the documented copy/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('The shell mounts the single recovery host', () => {
  const result = run(host, 'the shell mounts one host over its location recovery');
  assert.match(result.stdout, /the shell mounts one host/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
