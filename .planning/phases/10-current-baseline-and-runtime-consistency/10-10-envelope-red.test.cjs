// RED for 10-10 Task 1: the new forecast envelope tests run in the main tree
// with uncommitted compile stubs that keep HEAD semantics behind the new names:
// a Moon failure fails the whole forecast, days without usable weather are
// dropped (stale skipped), an unusable zone fails the list, no supported
// window or validity check, no availability/reason/provenance, the list waits
// for the weather and follows the weather days, and the projection keeps its
// previous value through a reload with no key.
const {test} = require('node:test');
const assert = require('node:assert/strict');
const {spawnSync} = require('node:child_process');
const ROOT = '/Users/hp/Desktop/Work/Repositories/Astr';
const FILE = 'test/features/forecast/data/forecast_envelope_test.dart';
const run = (name) => spawnSync('flutter', ['test', '--no-pub', '--timeout', '60s',
  FILE, '--plain-name', name, '--reporter', 'expanded'], {encoding: 'utf8', cwd: ROOT});
const TARGETS = [
  "ForecastRepository.getForecastData valid weather, Moon and zone keep the existing rating formula",
  "ForecastRepository.getForecastData a Moon failure is never 0% and withholds only that night",
  "ForecastRepository.getForecastData unavailable weather keeps the Moon and withholds the rating with the weather limit",
  "ForecastRepository.getForecastData a withheld zone is never Zone 1: facts stay, ratings carry the zone limit",
  "ForecastRepository.getForecastData pending inputs leave the rating pending while ready facts show",
  "forecastWeatherAt keeps the envelope distinctions covered valid hour",
  "forecastWeatherAt keeps the envelope distinctions stale but covered hour stays usable",
  "forecastWeatherAt keeps the envelope distinctions failed refresh that kept the hours stays usable",
  "forecastWeatherAt keeps the envelope distinctions offline with nothing retained",
  "forecastWeatherAt keeps the envelope distinctions denied",
  "forecastWeatherAt keeps the envelope distinctions corrupt cache",
  "forecastWeatherAt keeps the envelope distinctions missing coverage",
  "forecastWeatherAt keeps the envelope distinctions night beyond the retained window, even with hours",
  "forecastWeatherAt keeps the envelope distinctions hour missing inside the window",
  "forecastWeatherAt keeps the envelope distinctions invalid values",
  "forecastWeatherAt keeps the envelope distinctions pending weather is pending, and a thrown error is a failure with no limit",
  "forecast providers seven nights from the selected night at 22:00 in the place, each with its own facts",
  "forecast providers an unsupported selected date stays selected and keeps its astronomy",
  "forecast providers a stale envelope is usable and a zone outage never becomes Zone 1",
  "forecast providers astronomy does not wait for the weather",
  "forecast providers a new place is pending in the same frame and a late reply for the old place never shows",
  "forecast providers a new date is pending in the same frame and then starts at that night",
  "forecast providers recovered weather replaces the limit quietly for the same key"
];
for (const name of TARGETS) {
  test(`forecast: ${name}`, () => {
    const result = run(name);
    assert.match(result.stdout, new RegExp(name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&')));
    assert.equal(result.status, 0, result.stdout + result.stderr);
  });
}
