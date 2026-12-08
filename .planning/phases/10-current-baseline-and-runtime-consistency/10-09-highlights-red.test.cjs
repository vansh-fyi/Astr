// RED for 10-09 Task 3: the new highlights tests run in /tmp/astr10-09-red, a
// copy of HEAD b91959c lib/ plus one compile stub that keeps HEAD semantics:
// tonightHighlightsStateProvider projects HEAD's unkeyed
// tonightHighlightsProvider onto CurrentInput, keeping its previous value
// through a reload, with no key.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const RED = '/tmp/astr10-09-red';
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  file, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: RED});
const PROVIDER = 'test/features/dashboard/presentation/providers/tonight_highlights_provider_test.dart';
const FEED = 'test/features/dashboard/presentation/widgets/highlights_feed_test.dart';
for (const [file, name] of [
  [PROVIDER, 'a late reply for the previous place never enters the new feed'],
  [FEED, 'a later minute in the same night keeps the rows quietly'],
]) {
  test(`highlights: ${name}`, () => {
    const result = run(file, name);
    assert.match(result.stdout, new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });
}
