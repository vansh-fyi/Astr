// RED for 10-09 Task 1: the new card tests run in /tmp/astr10-09-red, a copy
// of HEAD 2833e8c lib/ plus compile stubs that keep HEAD semantics (the time
// cell and conditions card accept a state and ignore it; VisibilityMiniCard
// accepts a place and ignores it; moonPhaseStateProvider forwards the unkeyed
// astronomy provider, keeping its previous value through a reload).
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const RED = '/tmp/astr10-09-red';
const run = (file, name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  file, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: RED});
const CARD = 'test/features/dashboard/presentation/widgets/conditions_card_test.dart';
const MOON = 'test/features/dashboard/presentation/widgets/moon_mini_card_test.dart';
const VIS = 'test/features/dashboard/presentation/widgets/visibility_mini_card_test.dart';
const CELL = 'test/core/design/astr_widgets_test.dart';
for (const [file, name] of [
  [CARD, 'a new place replaces the times and facts in its first frame and rejects the late reply'],
  [CARD, 'a new date replaces the times at once; a later minute refreshes quietly'],
  [CARD, 'a failed calculation says the times are unavailable, never no event'],
  [CARD, 'a withheld verdict and failed weather keep the independent night facts and times'],
  [MOON, 'a new date drops the previous phase in its first frame and rejects the late reply'],
  [VIS, 'a zone settled for another place is loading, never the previous zone'],
  [VIS, 'a compatible stale zone is shown quietly, with no routine age notice'],
  [CELL, 'loading shows the shared spinner, never a time or --:--'],
]) {
  test(`cards: ${name}`, () => {
    const result = run(file, name);
    assert.match(result.stdout, new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });
}
