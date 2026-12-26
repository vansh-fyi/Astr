import '../../domain/identity/catalog_object.dart' show ObjectFamily;
import '../../domain/identity/catalogue_search.dart';

// A short in-memory hold for the answer to an online NAME search
// (docs/orbit-provider-contracts.md, plan 18-19, review finding WR-06).
//
// A name search is one explicit person action, but Retry, a re-submit and the
// hand-over from the Sky Map make a repeat of the same text cheap. JPL SBDB and
// Sesame name searches are repeated from this hold when the last answer to the
// same text was a match or a clean no match. SATCAT does not use it: its repeat is
// kept by the durable CelesTrak record, which also holds across a restart.
//
// What it holds, and no more:
//
// * Only an answer the provider gave: `match` or `noMatch`, and never one that
//   carries a cursor. An outage, a rate limit, a timeout, no connection, an
//   unsupported or malformed answer, a pending or cancelled search is never held,
//   so a failure is never remembered as an answer.
// * Only for a name search. An exact designation and a followed candidate never
//   read or keep, so a person's explicit lookup always asks.
// * Memory only: nothing is stored, logged or sent anywhere, and it ends with the
//   process.
// * A held answer is repeated for the same operation, the same online family and
//   the same lowercased, whitespace-collapsed text, and only for a query whose own
//   key and mode are the ones the answer was made for. It reports zero bytes, since
//   nothing was transferred, so the search's 100 KB accounting stays honest.

/// How long a name answer is repeated without asking again. A proposal, not a
/// provider rule: long enough for a Retry, a re-submit or a hand-over, short enough
/// that a catalogue change is seen at the next search of the day.
const Duration kCatalogueNameHold = Duration(minutes: 5);

/// How many name answers are held at once. A proposal: the oldest is dropped
/// beyond it, so the hold cannot grow with what was searched.
const int kCatalogueNameHoldEntries = 16;

/// The in-memory hold of one adapter. See the file header.
final class CatalogueNameHold {
  CatalogueNameHold({
    DateTime Function()? now,
    this.hold = kCatalogueNameHold,
    this.capacity = kCatalogueNameHoldEntries,
  }) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// How long an answer is repeated.
  final Duration hold;

  /// How many answers are kept.
  final int capacity;

  final Map<String, ({CatalogueSearchSourceResult result, DateTime at})> _held =
      <String, ({CatalogueSearchSourceResult result, DateTime at})>{};

  /// The key an answer is held under: the operation, the online family (or none)
  /// and the lowercased text with runs of whitespace collapsed to one space.
  static String keyFor(String operationId, ObjectFamily? family, String text) =>
      '$operationId|${family?.name ?? 'none'}|${text.trim().split(RegExp(r'\s+')).join(' ').toLowerCase()}';

  /// A copy of the held answer for [key] with its bytes set to zero, or null. The
  /// answer is repeated only while it is younger than [hold] (the absolute
  /// difference, so a clock set back does not extend it) and only for a [query]
  /// whose key and mode are the ones it was made for; otherwise the entry is
  /// dropped.
  CatalogueSearchSourceResult? read(String key, CatalogueSearchQuery query) {
    final ({CatalogueSearchSourceResult result, DateTime at})? entry = _held[key];
    if (entry == null) return null;
    final CatalogueSearchSourceResult held = entry.result;
    if (_now().difference(entry.at).abs() >= hold || held.queryKey != query.aliasKey || held.mode != query.mode) {
      _held.remove(key);
      return null;
    }
    return CatalogueSearchSourceResult(
      sourceId: held.sourceId,
      state: held.state,
      mode: held.mode,
      queryKey: held.queryKey,
      namespace: held.namespace,
      release: held.release,
      complete: held.complete,
      truncated: held.truncated,
      reason: held.reason,
      candidates: held.candidates,
      // No bytes: nothing was transferred for the repeat.
    );
  }

  /// Keeps [result] under [key] when it is an answer worth repeating: a match or
  /// a clean no match with no cursor. Anything else is not kept. The oldest entry
  /// goes when the hold is full.
  void keep(String key, CatalogueSearchSourceResult result) {
    if (!result.isUsable || result.cursor != null) return;
    _held.remove(key);
    while (_held.length >= capacity && _held.isNotEmpty) {
      _held.remove(_held.keys.first);
    }
    _held[key] = (result: result, at: _now());
  }
}
