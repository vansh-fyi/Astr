const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', file, '--plain-name', name, '--reporter', 'expanded'],
  {encoding: 'utf8'});
test('Late launch result never moves a navigating user', () => {
  const result = run('test/app/router/startup_routing_test.dart', 'late startup state and a late launch result never move a navigating user');
  assert.match(result.stdout, /late startup state and a late launch result/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Startup stays on the real stage until usable, then opens Home', () => {
  const result = run('test/app/router/startup_routing_test.dart', 'stays on startup with the real stage until usable, then opens Home');
  assert.match(result.stdout, /stays on startup with the real stage/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Startup names Loading sky data then Finding your location', () => {
  const result = run('test/features/splash/presentation/initialization_provider_test.dart', 'names Loading sky data while the kernel loads, then Finding your location');
  assert.match(result.stdout, /names Loading sky data while the kernel loads/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
test('Startup route shows the critical failure with Retry', () => {
  const result = run('test/features/splash/presentation/splash_screen_test.dart', 'a critical failure shows the shared error status and Retry');
  assert.match(result.stdout, /a critical failure shows the shared error status/);
  assert.equal(result.status, 0, result.stdout + result.stderr);
});
