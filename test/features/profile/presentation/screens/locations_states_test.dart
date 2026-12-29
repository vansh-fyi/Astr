// Phase 19 acceptance (plan 19-27, D-09, UX-02) of Locations and Add location: the state cells that the audit in
// .planning/ui-reviews/phase-19/astr-19-27-evidence.md found uncovered by the earlier tests. These tests pin what the
// screens say and that no state invents a sentence, a status line or a pill beyond the owner's rows.
//
//   1. Locations: loading as its own named test, the words of every state, the repository-read failure, narrow width
//      (320, OPEN-10) and 200 percent text.
//   2. Add location: loading while searching ("Searching"), a failed or empty search (the owner's row GAP2-3.6 in
//      19-OWNER-DECISIONS.md: the two sentences Objects uses), a late older answer, and narrow width with 200 percent text.
//   3. The options sheet at 320 wide and 200 percent text.
//
// Every source is a fake: no network, disk, plugin or real timer is involved.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:astr/core/design/astr_feedback.dart';
import 'package:astr/core/design/astr_glass.dart';
import 'package:astr/core/design/astr_list.dart';
import 'package:astr/core/design/astr_theme.dart';
import 'package:astr/core/widgets/red_mode_overlay.dart';
import 'package:astr/features/profile/presentation/profile_screen.dart';
import 'package:astr/features/profile/presentation/providers/settings_provider.dart';
import 'package:astr/core/design/astr_widgets.dart';
import 'package:astr/core/error/failure.dart';
import 'package:astr/features/context/domain/entities/astr_context.dart';
import 'package:astr/features/context/domain/entities/geo_location.dart';
import 'package:astr/features/context/domain/repositories/i_geocoding_repository.dart';
import 'package:astr/features/context/presentation/providers/astr_context_provider.dart';
import 'package:astr/features/context/presentation/providers/geocoding_provider.dart';
import 'package:astr/features/profile/data/repositories/location_repository_impl.dart';
import 'package:astr/features/profile/domain/entities/user_location.dart';
import 'package:astr/features/profile/presentation/providers/user_locations_provider.dart';
import 'package:astr/features/profile/presentation/screens/add_location_screen.dart';
import 'package:astr/features/profile/presentation/screens/locations_screen.dart';
import 'package:astr/features/profile/presentation/widgets/location_options_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../widgets/location_options_sheet_test.dart' show LocationsSpy, place;

/// The OPEN-10 narrow acceptance width.
const Size narrow = Size(320, 2400);

/// Pending until its gate completes, so the loading frame can be looked at.
class PendingLocations extends UserLocationsNotifier {
  PendingLocations(this.gate);
  final Completer<List<UserLocation>> gate;
  @override
  Future<List<UserLocation>> build() => gate.future;
}

class FailedLocations extends UserLocationsNotifier {
  @override
  Future<List<UserLocation>> build() async => throw Exception('the read failed');
}

class ScriptedGeocoding implements IGeocodingRepository {
  ScriptedGeocoding(this.answer);
  final Future<Either<Failure, List<GeoLocation>>> Function(String query) answer;
  int searches = 0;
  @override
  Future<Either<Failure, List<GeoLocation>>> searchLocations(String query) {
    searches++;
    return answer(query);
  }

  @override
  Future<Either<Failure, String>> getPlaceName(double lat, double lon) async => const Right('Hill');
}

/// The real repository's contract with a scripted read: what getAllLocations answers is set by the test, and every
/// save is counted. Used with the real [UserLocationsNotifier] (plan 19-39, finding 3.7), because the fakes above
/// override the notifier itself and so never proved the path from a failed read to the screens.
class ScriptedLocationRepository implements LocationRepositoryImpl {
  ScriptedLocationRepository(this.read);
  Either<Failure, List<UserLocation>> read;
  final List<UserLocation> saved = <UserLocation>[];
  @override
  Future<Either<Failure, List<UserLocation>>> getAllLocations() async => read;
  @override
  Future<Either<Failure, void>> saveLocation(UserLocation location) async {
    saved.add(location);
    return const Right<Failure, void>(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A selected place that is only recorded: no GPS, no disk.
class RecordingObserver extends AstrContextNotifier {
  final List<GeoLocation> chosen = <GeoLocation>[];
  @override
  Future<AstrContext> build() async => AstrContext(
      selectedDate: DateTime(2025), location: const GeoLocation(latitude: 3, longitude: 4), origin: SelectionOrigin.manual);
  @override
  Future<void> updateLocation(GeoLocation location,
      {DateTime? recordedAt, SelectionOrigin origin = SelectionOrigin.manual}) async {
    chosen.add(location);
  }
}

const Failure unreadable = DatabaseFailure('the database could not be read');

final List<UserLocation> _longNames = <UserLocation>[
  place.copyWith(id: 'one', name: 'A Very Long Observing Site Name Beyond Any Town', isPinned: true),
  place.copyWith(id: 'two', name: 'Second Site With Another Long Name', latitude: -33.8688, longitude: 151.2093),
];

Future<void> pump(WidgetTester tester, Widget home, List<Override> overrides,
    {Size size = const Size(390, 844), double scale = 1}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
      overrides: overrides,
      child: MaterialApp(
          builder: (BuildContext context, Widget? child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)), child: child!),
          home: home)));
}

Finder field(String label) =>
    find.descendant(of: find.widgetWithText(AstrGlassTextField, label), matching: find.byType(TextField));

/// Every string the screen draws, in tree order.
List<String> words(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((Text t) => t.data ?? t.textSpan?.toPlainText() ?? '')
    .where((String s) => s.isNotEmpty)
    .toList();

void main() {
  group('Locations', () {
    testWidgets('loading: the spinner and "Loading locations", and nothing else, until the read answers',
        (WidgetTester tester) async {
      final Completer<List<UserLocation>> gate = Completer<List<UserLocation>>();
      await pump(tester, const LocationsScreen(),
          <Override>[userLocationsNotifierProvider.overrideWith(() => PendingLocations(gate))]);
      await tester.pump();
      expect(find.text('Loading locations'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      expect(find.text('No saved locations'), findsNothing);
      expect(find.text('Locations unavailable'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      gate.complete(<UserLocation>[place]);
      await tester.pumpAndSettle();
      expect(find.text('Loading locations'), findsNothing);
      expect(find.text('Hill'), findsOneWidget);
    });

    testWidgets('error: a read that throws is "Locations unavailable" with no Retry, pill or sentence of its own',
        (WidgetTester tester) async {
      await pump(tester, const LocationsScreen(),
          <Override>[userLocationsNotifierProvider.overrideWith(FailedLocations.new)]);
      await tester.pumpAndSettle();
      expect(find.text('Locations unavailable'), findsOneWidget);
      expect(find.text('Loading locations'), findsNothing);
      expect(find.text('No saved locations'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      // The '!' is the error status's own mark, drawn as a glyph in the existing component.
      expect(words(tester), <String>['Locations', '!', 'Locations unavailable']);
    });

    testWidgets('empty: no saved places is "No saved locations" with the one Add location action, and no pill',
        (WidgetTester tester) async {
      await pump(tester, const LocationsScreen(),
          <Override>[userLocationsNotifierProvider.overrideWith(LocationsSpy.new)]);
      await tester.pumpAndSettle();
      expect(find.text('No saved locations'), findsOneWidget);
      expect(find.text('Locations unavailable'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      // The header tile is labelled, not drawn as text; the status action is the one visible Add location.
      expect(find.text('Add location'), findsOneWidget);
      expect(find.bySemanticsLabel('Add location'), findsWidgets);
    });

    testWidgets('data: one row per place with its coordinates, the Pinned pill only on a pinned place, no status',
        (WidgetTester tester) async {
      await pump(tester, const LocationsScreen(), <Override>[
        userLocationsNotifierProvider.overrideWith(() => LocationsSpy(locations: _longNames))
      ]);
      await tester.pumpAndSettle();
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.text('A Very Long Observing Site Name Beyond Any Town'), findsOneWidget);
      expect(find.text('Second Site With Another Long Name'), findsOneWidget);
      expect(find.text('-33.8688, 151.2093'), findsOneWidget);
      expect(find.byType(AstrPill), findsOneWidget);
      expect(find.text('Pinned'), findsOneWidget);
    });

    // Stale or offline: Locations reads the phone's own database, so there is no offline state. A place not viewed for
    // a long time is stale, and staleness is deliberately not drawn (locations_screen_test.dart pins that no Stale pill
    // appears). The two together are the whole of the stale cell.

    testWidgets('at 320 wide and 200 percent text the long names and the options tiles wrap with no overflow',
        (WidgetTester tester) async {
      await pump(tester, const LocationsScreen(), <Override>[
        userLocationsNotifierProvider.overrideWith(() => LocationsSpy(locations: _longNames))
      ], size: narrow, scale: 2);
      await tester.pumpAndSettle();
      // Regression (found by this plan): a pinned row's Pinned pill and Options tile were a Row inside the row's
      // trailing Wrap, so at 320 wide and 150 percent text or more they overflowed by up to 47 pixels. They now wrap.
      expect(tester.takeException(), isNull, reason: 'no overflow');
      expect(find.text('A Very Long Observing Site Name Beyond Any Town'), findsOneWidget);
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.bySemanticsLabel('Options for Second Site With Another Long Name'), findsOneWidget);
    });

    for (final ({String name, Override override, String words}) s in <({String name, Override override, String words})>[
      (
        name: 'loading',
        override: userLocationsNotifierProvider.overrideWith(() => PendingLocations(Completer<List<UserLocation>>())),
        words: 'Loading locations'
      ),
      (name: 'error', override: userLocationsNotifierProvider.overrideWith(FailedLocations.new), words: 'Locations unavailable'),
      (name: 'empty', override: userLocationsNotifierProvider.overrideWith(LocationsSpy.new), words: 'No saved locations'),
    ]) {
      testWidgets('at 320 wide and 200 percent text the ${s.name} status reads "${s.words}" with no overflow',
          (WidgetTester tester) async {
        await pump(tester, const LocationsScreen(), <Override>[s.override], size: narrow, scale: 2);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull, reason: 'no overflow');
        expect(find.text(s.words), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });

  group('Add location', () {
    Future<void> search(WidgetTester tester, String query) async {
      await tester.enterText(field('Search'), query);
      await tester.pump(const Duration(milliseconds: 501));
    }

    testWidgets('loading: while the search is out the one "Searching" status shows, and goes when it answers',
        (WidgetTester tester) async {
      final Completer<Either<Failure, List<GeoLocation>>> gate = Completer<Either<Failure, List<GeoLocation>>>();
      final ScriptedGeocoding geocoding = ScriptedGeocoding((_) => gate.future);
      await pump(tester, const AddLocationScreen(),
          <Override>[geocodingRepositoryProvider.overrideWithValue(geocoding)]);
      await search(tester, 'Hill');
      expect(geocoding.searches, 1);
      expect(find.text('Searching'), findsOneWidget);
      expect(find.byType(AstrSpinner), findsOneWidget);
      gate.complete(const Right(<GeoLocation>[GeoLocation(latitude: -12, longitude: 20, name: 'Hill, Country')]));
      await tester.pumpAndSettle();
      expect(find.text('Searching'), findsNothing);
      expect(find.text('Hill, Country'), findsOneWidget);
    });

    // Owner row GAP2-3.6 (19-OWNER-DECISIONS.md, 2026-12-29): a search with no match says "No results found" and a
    // failed search says "Couldn't search right now", the words Objects already uses; manual entry stays offered.
    final List<String> startWords = <String>[];
    testWidgets('data: the starting screen is the heading, the search field and "Enter coordinates manually"',
        (WidgetTester tester) async {
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async => const Right(<GeoLocation>[])))
      ]);
      await tester.pump();
      startWords
        ..clear()
        ..addAll(words(tester));
      expect(startWords, contains('Add Location'));
      expect(startWords, contains('Enter coordinates manually'));
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
    });

    final Map<String, (Future<Either<Failure, List<GeoLocation>>> Function(String), String, AstrStatusKind)> outcomes =
        <String, (Future<Either<Failure, List<GeoLocation>>> Function(String), String, AstrStatusKind)>{
      'offline or server failure': (
        (_) async => const Left(ServerFailure('no connection')),
        "Couldn't search right now",
        AstrStatusKind.unavailable
      ),
      'a repository that throws': (
        (_) async => throw Exception('socket closed'),
        "Couldn't search right now",
        AstrStatusKind.unavailable
      ),
      'a search with no match': (
        (_) async => const Right(<GeoLocation>[]),
        'No results found',
        AstrStatusKind.empty
      ),
    };
    outcomes.forEach((String name, (Future<Either<Failure, List<GeoLocation>>> Function(String), String, AstrStatusKind) o) {
      testWidgets('error and empty: $name shows the one status "${o.$2}", no rows, no pill, and manual entry stays offered',
          (WidgetTester tester) async {
        await pump(tester, const AddLocationScreen(),
            <Override>[geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding(o.$1))]);
        await tester.pump();
        await search(tester, 'Nowhere');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Searching'), findsNothing);
        expect(find.byType(AstrStatus), findsOneWidget);
        expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).kind, o.$3);
        expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).title, o.$2);
        expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).detail, isNull);
        expect(tester.widget<AstrStatus>(find.byType(AstrStatus)).actionLabel, isNull);
        expect(find.text(o.$2), findsOneWidget);
        expect(find.byType(AstrPill), findsNothing);
        expect(find.byType(AstrListRow), findsNothing);
        expect(find.text('Enter coordinates manually'), findsOneWidget);
      });
    });

    testWidgets('a failed search drops the rows of the previous search', (WidgetTester tester) async {
      int call = 0;
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async {
          call++;
          return call == 1
              ? const Right(<GeoLocation>[GeoLocation(latitude: -12, longitude: 20, name: 'Hill, Country')])
              : const Left(ServerFailure('no connection'));
        }))
      ]);
      await search(tester, 'Hill');
      await tester.pumpAndSettle();
      expect(find.byType(AstrListRow), findsOneWidget);
      await search(tester, 'Hillx');
      await tester.pumpAndSettle();
      expect(find.byType(AstrListRow), findsNothing);
      expect(find.text("Couldn't search right now"), findsOneWidget);
      expect(find.text('Enter coordinates manually'), findsOneWidget);
    });

    testWidgets('two searches where the first answers after the second keep the second outcome and its status',
        (WidgetTester tester) async {
      final Completer<Either<Failure, List<GeoLocation>>> first = Completer<Either<Failure, List<GeoLocation>>>();
      final Completer<Either<Failure, List<GeoLocation>>> second = Completer<Either<Failure, List<GeoLocation>>>();
      final List<Completer<Either<Failure, List<GeoLocation>>>> gates =
          <Completer<Either<Failure, List<GeoLocation>>>>[first, second];
      int call = 0;
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) => gates[call++].future))
      ]);
      await search(tester, 'Hi');
      await search(tester, 'Hill');
      expect(call, 2);
      expect(find.text('Searching'), findsOneWidget);
      // The newer search answers first, with no match.
      second.complete(const Right(<GeoLocation>[]));
      await tester.pumpAndSettle();
      expect(find.text('No results found'), findsOneWidget);
      expect(find.text('Searching'), findsNothing);
      // The older search answers last, with a failure; it changes nothing.
      first.complete(const Left(ServerFailure('late')));
      await tester.pumpAndSettle();
      expect(find.text('No results found'), findsOneWidget);
      expect(find.text("Couldn't search right now"), findsNothing);
      expect(find.byType(AstrListRow), findsNothing);
    });

    testWidgets('a late older answer does not end the Searching status of the newer search', (WidgetTester tester) async {
      final Completer<Either<Failure, List<GeoLocation>>> first = Completer<Either<Failure, List<GeoLocation>>>();
      final Completer<Either<Failure, List<GeoLocation>>> second = Completer<Either<Failure, List<GeoLocation>>>();
      final List<Completer<Either<Failure, List<GeoLocation>>>> gates =
          <Completer<Either<Failure, List<GeoLocation>>>>[first, second];
      int call = 0;
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) => gates[call++].future))
      ]);
      await search(tester, 'Hi');
      await search(tester, 'Hill');
      first.complete(const Right(<GeoLocation>[GeoLocation(latitude: 1, longitude: 2, name: 'Hit, Country')]));
      await tester.pump();
      await tester.pump();
      expect(find.text('Searching'), findsOneWidget, reason: 'the newer search is still out');
      expect(find.byType(AstrListRow), findsNothing, reason: 'the older rows are dropped');
      second.complete(const Right(<GeoLocation>[GeoLocation(latitude: 3, longitude: 4, name: 'Hill, Country')]));
      await tester.pumpAndSettle();
      expect(find.text('Searching'), findsNothing);
      expect(find.text('Hill, Country'), findsOneWidget);
    });

    testWidgets('typing after an outcome removes its status at once', (WidgetTester tester) async {
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async => const Right(<GeoLocation>[])))
      ]);
      await search(tester, 'Nowhere');
      await tester.pumpAndSettle();
      expect(find.text('No results found'), findsOneWidget);
      await tester.enterText(field('Search'), 'Nowhere2');
      await tester.pump();
      expect(find.text('No results found'), findsNothing);
      expect(find.byType(AstrStatus), findsNothing);
      await tester.pump(const Duration(milliseconds: 501));
      await tester.pumpAndSettle();
      expect(find.text('No results found'), findsOneWidget);
    });

    testWidgets('clearing the field clears results, status and the running search at once, and a later answer changes nothing',
        (WidgetTester tester) async {
      final Completer<Either<Failure, List<GeoLocation>>> gate = Completer<Either<Failure, List<GeoLocation>>>();
      await pump(tester, const AddLocationScreen(),
          <Override>[geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) => gate.future))]);
      await search(tester, 'Hill');
      expect(find.text('Searching'), findsOneWidget);
      await tester.enterText(field('Search'), '');
      await tester.pump();
      expect(find.text('Searching'), findsNothing, reason: 'cleared at once, not after the debounce');
      gate.complete(const Right(<GeoLocation>[GeoLocation(latitude: 3, longitude: 4, name: 'Hill, Country')]));
      await tester.pumpAndSettle();
      expect(find.byType(AstrListRow), findsNothing);
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.text('Enter coordinates manually'), findsOneWidget);
    });

    testWidgets('clearing the field after an outcome removes the status and the rows', (WidgetTester tester) async {
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async => const Left(ServerFailure('x'))))
      ]);
      await search(tester, 'Hill');
      await tester.pumpAndSettle();
      expect(find.text("Couldn't search right now"), findsOneWidget);
      await tester.enterText(field('Search'), '');
      await tester.pump();
      expect(find.byType(AstrStatus), findsNothing);
    });

    testWidgets('selecting a result leaves no status behind', (WidgetTester tester) async {
      await pump(tester, const AddLocationScreen(), <Override>[
        geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async => const Right(<GeoLocation>[
              GeoLocation(latitude: -12, longitude: 20, name: 'Hill, Country')
            ])))
      ]);
      await search(tester, 'Hill');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hill, Country').last);
      await tester.pumpAndSettle();
      expect(find.byType(AstrStatus), findsNothing);
      expect(find.byType(AstrListRow), findsNothing);
    });

    for (final (String, Future<Either<Failure, List<GeoLocation>>> Function(String)) o in <(String, Future<Either<Failure, List<GeoLocation>>> Function(String))>[
      ('No results found', (_) async => const Right(<GeoLocation>[])),
      ("Couldn't search right now", (_) async => const Left(ServerFailure('x'))),
    ]) {
      testWidgets('at 320 wide and 200 percent text "${o.$1}" wraps with no overflow', (WidgetTester tester) async {
        await pump(tester, const AddLocationScreen(),
            <Override>[geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding(o.$2))],
            size: narrow, scale: 2);
        await search(tester, 'Nowhere');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(o.$1), findsOneWidget);
        expect(find.text('Enter coordinates manually'), findsOneWidget);
      });
    }

    testWidgets('at 320 wide and 200 percent text the results, the manual fields and the N S E W choices wrap with no overflow',
        (WidgetTester tester) async {
      final ScriptedGeocoding geocoding = ScriptedGeocoding((_) async => const Right(<GeoLocation>[
            GeoLocation(latitude: -12, longitude: 20, name: 'A Very Long Place Name, Some Region With A Long Name, Country'),
            GeoLocation(latitude: 2, longitude: 3, name: 'Park, Country'),
          ]));
      await pump(tester, const AddLocationScreen(),
          <Override>[geocodingRepositoryProvider.overrideWithValue(geocoding)],
          size: narrow, scale: 2);
      await search(tester, 'Long');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'results do not overflow');
      expect(find.text('A Very Long Place Name'), findsOneWidget);
      await tester.tap(find.text('Park'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'manual entry does not overflow');
      expect(find.text('Save Location'), findsOneWidget);
      expect(find.text('N'), findsOneWidget);
      expect(find.text('W'), findsOneWidget);
    });

    testWidgets('at 320 wide and 200 percent text the Searching status and the empty start screen have no overflow',
        (WidgetTester tester) async {
      final Completer<Either<Failure, List<GeoLocation>>> gate = Completer<Either<Failure, List<GeoLocation>>>();
      await pump(tester, const AddLocationScreen(),
          <Override>[geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) => gate.future))],
          size: narrow, scale: 2);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('Enter coordinates manually'), findsOneWidget);
      await search(tester, 'Hill');
      expect(find.text('Searching'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('at 320 wide and 200 percent text editing a place keeps every field and the Update action in view',
        (WidgetTester tester) async {
      await pump(tester, AddLocationScreen(locationToEdit: _longNames.first), <Override>[
        userLocationsNotifierProvider.overrideWith(LocationsSpy.new),
      ], size: narrow, scale: 2);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Edit Location'), findsOneWidget);
      expect(find.text('Update Location'), findsOneWidget);
    });
  });

  group('Location options sheet', () {
    testWidgets('at 320 wide and 200 percent text the title, the coordinates and the three rows wrap with no overflow',
        (WidgetTester tester) async {
      final UserLocation long = _longNames.first;
      tester.view.physicalSize = narrow;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
          overrides: <Override>[userLocationsNotifierProvider.overrideWith(LocationsSpy.new)],
          child: MaterialApp(
              builder: (BuildContext context, Widget? child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)), child: child!),
              home: Scaffold(
                  body: Consumer(
                      builder: (BuildContext context, WidgetRef ref, _) => AstrGlassButton(
                          label: 'Options', onPressed: () => showLocationOptions(context, ref, long)))))));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'no overflow in the sheet');
      expect(find.text(long.name), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Unpin'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  // Plan 19-39, finding 3.7 (UX-02): a failed read of the saved places is an error, not an empty list. These use the
  // real notifier over a scripted repository.
  group('A failed read of the saved places', () {
    testWidgets('Locations says "Locations unavailable" and not "No saved locations"', (WidgetTester tester) async {
      final ScriptedLocationRepository repository = ScriptedLocationRepository(const Left<Failure, List<UserLocation>>(unreadable));
      await pump(tester, const LocationsScreen(), <Override>[locationRepositoryProvider.overrideWithValue(repository)]);
      await tester.pumpAndSettle();
      expect(find.text('Locations unavailable'), findsOneWidget);
      expect(find.text('No saved locations'), findsNothing);
      expect(find.byType(AstrPill), findsNothing);
      expect(words(tester), <String>['Locations', '!', 'Locations unavailable']);
    });

    testWidgets('an empty read is still "No saved locations"', (WidgetTester tester) async {
      final ScriptedLocationRepository repository = ScriptedLocationRepository(const Right<Failure, List<UserLocation>>(<UserLocation>[]));
      await pump(tester, const LocationsScreen(), <Override>[locationRepositoryProvider.overrideWithValue(repository)]);
      await tester.pumpAndSettle();
      expect(find.text('No saved locations'), findsOneWidget);
      expect(find.text('Locations unavailable'), findsNothing);
    });

    testWidgets('reading again after the failure brings the list back', (WidgetTester tester) async {
      final ScriptedLocationRepository repository = ScriptedLocationRepository(const Left<Failure, List<UserLocation>>(unreadable));
      await pump(tester, const LocationsScreen(), <Override>[locationRepositoryProvider.overrideWithValue(repository)]);
      await tester.pumpAndSettle();
      expect(find.text('Locations unavailable'), findsOneWidget);
      repository.read = Right<Failure, List<UserLocation>>(<UserLocation>[place]);
      ProviderScope.containerOf(tester.element(find.byType(LocationsScreen))).invalidate(userLocationsNotifierProvider);
      await tester.pumpAndSettle();
      expect(find.text('Locations unavailable'), findsNothing);
      expect(find.text('Hill'), findsOneWidget);
    });

    testWidgets('Add location still saves a place by manual entry, once, while the read fails', (WidgetTester tester) async {
      final ScriptedLocationRepository repository = ScriptedLocationRepository(const Left<Failure, List<UserLocation>>(unreadable));
      final GoRouter router = GoRouter(initialLocation: '/start', routes: <RouteBase>[
        GoRoute(
            path: '/start',
            builder: (BuildContext context, GoRouterState state) => Scaffold(
                body: TextButton(onPressed: () => context.push('/add'), child: const Text('Open add')))),
        GoRoute(path: '/add', builder: (BuildContext context, GoRouterState state) => const AddLocationScreen()),
      ]);
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(390, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final RecordingObserver observer = RecordingObserver();
      await tester.pumpWidget(ProviderScope(
          overrides: <Override>[
            locationRepositoryProvider.overrideWithValue(repository),
            astrContextProvider.overrideWith(() => observer),
            geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async => const Right(<GeoLocation>[]))),
          ],
          child: MaterialApp.router(routerConfig: router)));
      await tester.tap(find.text('Open add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enter coordinates manually'));
      await tester.pumpAndSettle();
      await tester.enterText(field('Name'), 'Dark Ridge');
      await tester.enterText(field('Latitude'), '12.5');
      await tester.enterText(field('Longitude'), '20.25');
      await tester.ensureVisible(find.text('Save Location'));
      await tester.tap(find.text('Save Location'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Invalid coordinates'), findsNothing);
      expect(find.text('Location added successfully'), findsOneWidget);
      expect(repository.saved, hasLength(1));
      expect(repository.saved.single.name, 'Dark Ridge');
      expect(repository.saved.single.latitude, 12.5);
      expect(repository.saved.single.longitude, 20.25);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
    });
  });

  // ---- Evidence captures (opt-in) ------------------------------------------------------------------------------
  //
  // Not a check. With ASTR_CAPTURE_DIR set, the real Settings, Locations and Add location screens are drawn in the
  // states that cannot be reached live (loading, error, empty, a failed search, manual entry) and at the 320 narrow
  // width, plain and under the Red Mode overlay, and written as PNG files with the real fonts so they can be looked
  // at. They are widget-rendered fixtures, not a device and not the running app.
  final String? captureDir = Platform.environment['ASTR_CAPTURE_DIR'];
  group('evidence captures (plan 19-27)', skip: captureDir == null ? 'set ASTR_CAPTURE_DIR to write the screenshots' : false, () {
    final GlobalKey frame = GlobalKey();

    Future<void> fonts(WidgetTester tester) async {
      Future<void> load(String family, List<String> assets) async {
        final FontLoader loader = FontLoader(family);
        for (final String a in assets) {
          loader.addFont(rootBundle.load(a));
        }
        await loader.load();
      }

      await tester.runAsync(() async {
        await load('Inter', <String>['assets/fonts/Inter-Regular.ttf', 'assets/fonts/Inter-SemiBold.ttf']);
        await load('Satoshi', <String>[
          'assets/fonts/Satoshi-Bold.ttf',
          'assets/fonts/Satoshi-Medium.ttf',
          'assets/fonts/Satoshi-Regular.ttf',
          'assets/fonts/Satoshi-Light.ttf',
        ]);
        await load('packages/tabler_icons_plus/tabler-icons', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons.ttf']);
        await load('packages/tabler_icons_plus/tabler-icons-filled', <String>['packages/tabler_icons_plus/lib/fonts/tabler-icons-filled.ttf']);
      });
    }

    Future<void> shot(WidgetTester tester, String name) async {
      await tester.pump(const Duration(milliseconds: 600));
      tester.takeException();
      final RenderRepaintBoundary boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(frame));
      await tester.runAsync(() async {
        final ui.Image image = await boundary.toImage(pixelRatio: 2);
        final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        Directory(captureDir!).createSync(recursive: true);
        File('$captureDir/astr-19-27-$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      });
    }

    Future<void> show(WidgetTester tester, Widget home, List<Override> overrides, {required Size size, required bool red}) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      // Drop the previous scene first: the capture frame's GlobalKey would otherwise carry its State into the next.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(ProviderScope(
        key: UniqueKey(),
        overrides: overrides,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AstrTheme.dark,
          home: RepaintBoundary(key: frame, child: RedModeOverlay(enabled: red, child: home)),
        ),
      ));
      for (int i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    final List<UserLocation> places = <UserLocation>[
      place.copyWith(id: 'a', name: 'Test Dark Site', latitude: 31.9686, longitude: -99.9018, isPinned: true),
      place.copyWith(id: 'b', name: 'Test Hill', latitude: 51.5, longitude: -0.12),
      place.copyWith(id: 'c', name: 'Test Lake With A Long Name', latitude: -33.8688, longitude: 151.2093),
    ];
    const List<GeoLocation> found = <GeoLocation>[
      GeoLocation(latitude: 12, longitude: 20, name: 'Test Hill, Country'),
      GeoLocation(latitude: 2, longitude: 3, name: 'Test Hills Park, Other Country'),
    ];
    final List<({String name, Size size, bool red})> variants = <({String name, Size size, bool red})>[
      (name: 'phone', size: const Size(390, 844), red: false),
      (name: 'phone-red', size: const Size(390, 844), red: true),
      (name: 'narrow', size: const Size(320, 700), red: false),
      (name: 'narrow-red', size: const Size(320, 700), red: true),
    ];

    // Settings error first: the version lookup caches its first success for the whole file.
    testWidgets('Settings: the failed version lookup', (WidgetTester tester) async {
      await fonts(tester);
      const MethodChannel channel = MethodChannel('dev.fluttercommunity.plus/package_info');
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async => throw PlatformException(code: 'unavailable'));
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      for (final ({String name, Size size, bool red}) v in variants) {
        await show(tester, const ProfileScreen(), <Override>[settingsNotifierProvider.overrideWith(_CapSettings.new)],
            size: v.size, red: v.red);
        await shot(tester, 'settings-error-${v.name}');
      }
    });

    testWidgets('Settings: data', (WidgetTester tester) async {
      await fonts(tester);
      PackageInfo.setMockInitialValues(
          appName: 'Astr', packageName: 'app.astr', version: '1.0.0', buildNumber: '1', buildSignature: '');
      for (final ({String name, Size size, bool red}) v in variants) {
        await show(tester, const ProfileScreen(), <Override>[settingsNotifierProvider.overrideWith(_CapSettings.new)],
            size: v.size, red: v.red);
        await shot(tester, 'settings-data-${v.name}');
      }
    });

    testWidgets('Locations: data, loading, error, empty', (WidgetTester tester) async {
      await fonts(tester);
      for (final ({String name, Size size, bool red}) v in variants) {
        final Map<String, Override> scenes = <String, Override>{
          'data': userLocationsNotifierProvider.overrideWith(() => LocationsSpy(locations: places)),
          'loading': userLocationsNotifierProvider.overrideWith(() => PendingLocations(Completer<List<UserLocation>>())),
          'error': userLocationsNotifierProvider.overrideWith(FailedLocations.new),
          'empty': userLocationsNotifierProvider.overrideWith(LocationsSpy.new),
        };
        for (final MapEntry<String, Override> e in scenes.entries) {
          await show(tester, const LocationsScreen(), <Override>[e.value], size: v.size, red: v.red);
          await shot(tester, 'locations-${e.key}-${v.name}');
        }
      }
    });

    testWidgets('Add location: start, results, searching, failed search, manual entry', (WidgetTester tester) async {
      await fonts(tester);
      for (final ({String name, Size size, bool red}) v in variants) {
        final Map<String, Future<Either<Failure, List<GeoLocation>>> Function(String)?> scenes =
            <String, Future<Either<Failure, List<GeoLocation>>> Function(String)?>{
          'start': null,
          'results': (_) async => const Right(found),
          'searching': (_) => Completer<Either<Failure, List<GeoLocation>>>().future,
          'failed': (_) async => const Left(ServerFailure('no connection')),
          'noresults': (_) async => const Right(<GeoLocation>[]),
        };
        for (final MapEntry<String, Future<Either<Failure, List<GeoLocation>>> Function(String)?> e in scenes.entries) {
          await show(tester, const AddLocationScreen(), <Override>[
            geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding(e.value ?? (_) async => const Right(found)))
          ], size: v.size, red: v.red);
          if (e.value != null) {
            await tester.enterText(field('Search'), 'Test Hill');
            await tester.pump(const Duration(milliseconds: 501));
            await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
            await tester.pump(const Duration(milliseconds: 50));
          }
          await shot(tester, 'add-location-${e.key}-${v.name}');
        }
        // Manual entry, reached through a result.
        await show(tester, const AddLocationScreen(), <Override>[
          geocodingRepositoryProvider.overrideWithValue(ScriptedGeocoding((_) async => const Right(found)))
        ], size: v.size, red: v.red);
        await tester.enterText(field('Search'), 'Test Hill');
        await tester.pump(const Duration(milliseconds: 501));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(find.text('Test Hill').last);
        await tester.pump(const Duration(milliseconds: 100));
        await shot(tester, 'add-location-manual-${v.name}');
      }
    });
  });
}

class _CapSettings extends SettingsNotifier {
  @override
  bool build() => false;
}
