import 'dart:async';
import 'dart:convert';

import 'package:astr/features/catalog/presentation/widgets/celestial_trivia_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:tabler_icons_plus/tabler_icons_plus.dart';

void main() {
  testWidgets('collapsed trivia fetches once and reopens a completed preview',
      (WidgetTester tester) async {
    const String article = 'Mercury (planet)';
    const String description = 'Mercury is the closest planet to the Sun.';
    final Completer<http.Response> response = Completer<http.Response>();
    final List<Uri> requests = <Uri>[];
    final MockClient client = MockClient((http.Request request) {
      requests.add(request.url);
      return response.future;
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CelestialTriviaCard(
            articleTitles: const <String>[article],
            client: client,
          ),
        ),
      ),
    );

    final Finder icon = find.byIcon(TablerIcons.infoCircle);
    expect(requests, isEmpty);
    expect(find.text('Loading Wikipedia description'), findsNothing);

    await tester.tap(icon);
    await tester.pump();
    expect(requests.single.queryParameters['titles'], article);
    expect(find.text('Loading Wikipedia description'), findsOneWidget);

    await tester.tap(icon);
    await tester.pump();
    expect(find.text('Loading Wikipedia description'), findsNothing);
    response.complete(http.Response(
      jsonEncode(<String, Object>{
        'query': <String, Object>{
          'pages': <Object>[
            <String, String>{
              'extract': description,
              'fullurl': 'https://en.wikipedia.org/wiki/Mercury_(planet)',
            },
          ],
        },
      }),
      200,
    ));
    await tester.pump();
    expect(find.text(description), findsNothing);

    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(find.text(description), findsOneWidget);
    expect(find.text('Wikipedia · CC BY-SA 4.0'), findsOneWidget);
    expect(requests, hasLength(1));
  });
}
