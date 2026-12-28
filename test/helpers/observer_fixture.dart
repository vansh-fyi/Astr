// The shared Observer fixture: a selectable observer context over two Indian places, moved unchanged from the
// removed Tonight's highlights provider test (Phase 19 plan 16, Pitfall 5) so the unrelated suites that
// import it no longer depend on a deleted file. Every value is made up for tests.
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const GeoLocation dehradun = GeoLocation(latitude: 30.33, longitude: 78.04);
const GeoLocation delhi = GeoLocation(latitude: 28.6, longitude: 77.2);

/// The shared observer: 09:00 UTC on 12 October 2026 at [start].
class Observer extends AstrContextNotifier {
  Observer([this.start = dehradun]);
  final GeoLocation start;

  @override
  Future<AstrContext> build() async =>
      AstrContext(selectedDate: DateTime.utc(2026, 10, 12, 9), location: start);

  void select({GeoLocation? place, DateTime? date}) {
    final AstrContext now = state.requireValue;
    state = AsyncData<AstrContext>(AstrContext(
        selectedDate: date ?? now.selectedDate, location: place ?? now.location, isCurrentTime: false));
  }
}
