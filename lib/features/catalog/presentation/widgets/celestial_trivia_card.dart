import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:tabler_icons_plus/tabler_icons_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_spacing.dart';

typedef _WikipediaSummary = ({String text, Uri source});

/// The same Wikipedia preview in both object sheets. A collapsed card waits
/// for its first expansion before fetching the description.
class CelestialTriviaCard extends StatefulWidget {
  const CelestialTriviaCard({
    super.key,
    required this.articleTitles,
    this.initiallyExpanded = false,
    this.client,
  });

  final List<String> articleTitles;
  final bool initiallyExpanded;
  final http.Client? client;

  @override
  State<CelestialTriviaCard> createState() => _CelestialTriviaCardState();
}

class _CelestialTriviaCardState extends State<CelestialTriviaCard> {
  // Current-screen work only: the previews live and die with this card. A
  // shared cache would keep an evicted object's text in memory outside the
  // catalogue's ownership, so nothing here outlives the sheet that asked.
  final Map<String, _WikipediaSummary> _cached = <String, _WikipediaSummary>{};

  late bool _expanded;
  Future<_WikipediaSummary?>? _summary;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    if (_expanded) _summary = _read();
  }

  @override
  void didUpdateWidget(CelestialTriviaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(oldWidget.articleTitles, widget.articleTitles) ||
        oldWidget.client != widget.client) {
      _summary = _expanded ? _read() : null;
    }
  }

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      if (_expanded) _summary ??= _read();
    });
  }

  Future<_WikipediaSummary?> _read() async {
    for (final String title in widget.articleTitles) {
      if (_cached[title] case final _WikipediaSummary summary) return summary;
      final Uri query =
          Uri.https('en.wikipedia.org', '/w/api.php', <String, String>{
        'action': 'query',
        'prop': 'extracts|info|pageprops',
        'inprop': 'url',
        'exintro': '1',
        'explaintext': '1',
        'exsentences': '2',
        'redirects': '1',
        'format': 'json',
        'formatversion': '2',
        'titles': title,
      });
      final http.Response response = await (widget.client?.get ??
          http.get)(query, headers: <String, String>{
        'User-Agent': 'Astr/1.0 (https://github.com/vansh-fyi/Astr)',
      }).timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) {
        throw const FormatException('Wikipedia request failed');
      }
      final Map<String, dynamic> payload =
          jsonDecode(response.body) as Map<String, dynamic>;
      final Map<String, dynamic> result =
          payload['query'] as Map<String, dynamic>;
      final Map<String, dynamic> page =
          (result['pages'] as List<dynamic>).single as Map<String, dynamic>;
      final Map<String, dynamic>? props =
          page['pageprops'] as Map<String, dynamic>?;
      final String? text = page['extract'] as String?;
      final Uri? source = Uri.tryParse(page['fullurl'] as String? ?? '');
      if (props?.containsKey('disambiguation') ?? false) continue;
      if (text == null ||
          text.trim().isEmpty ||
          source?.scheme != 'https' ||
          source?.host != 'en.wikipedia.org') {
        continue;
      }
      return _cached[title] = (text: text.trim(), source: source!);
    }
    return null;
  }

  Widget _description(AsyncSnapshot<_WikipediaSummary?> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const AstrStatus(
        kind: AstrStatusKind.loading,
        title: 'Loading Wikipedia description',
      );
    }
    if (snapshot.hasError) {
      return AstrStatus(
        kind: AstrStatusKind.unavailable,
        title: 'Wikipedia unavailable',
        actionLabel: 'Retry',
        onAction: () => setState(() => _summary = _read()),
      );
    }
    final _WikipediaSummary? summary = snapshot.data;
    if (summary == null) {
      return Text('No matching Wikipedia article', style: AstrText.labelSm);
    }
    void openArticle() => launchUrl(summary.source);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AstrSpace.f8,
      children: <Widget>[
        Text(summary.text, style: AstrText.body),
        AstrHitTarget(
          onPressed: openArticle,
          child: AstrGlassButton(
            label: 'Wikipedia · CC BY-SA 4.0',
            semanticLabel: 'Read the full Wikipedia article, CC BY-SA 4.0',
            icon: TablerIcons.externalLink,
            compact: true,
            variant: AstrButtonVariant.glass,
            onPressed: openArticle,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => AstrGlassCard(
        child: FutureBuilder<_WikipediaSummary?>(
          // An in-flight request can finish while the card is collapsed.
          future: _summary,
          builder: (BuildContext context,
                  AsyncSnapshot<_WikipediaSummary?> snapshot) =>
              Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: AstrSpace.f8,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(child: Text('Trivia', style: AstrText.heading)),
                  AstrHitTarget(
                    onPressed: _toggle,
                    child: AstrGlassTile(
                      icon: TablerIcons.infoCircle,
                      label: _expanded ? 'Hide trivia' : 'Show trivia',
                      selected: _expanded,
                      size: AstrTileSize.sm,
                      onPressed: _toggle,
                    ),
                  ),
                ],
              ),
              if (_expanded) _description(snapshot),
            ],
          ),
        ),
      );
}
