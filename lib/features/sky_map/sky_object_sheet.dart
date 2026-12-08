import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ionicons/ionicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_roles.dart';

typedef SkySummary = ({String text, Uri source});

class SkyObjectSheet extends StatefulWidget {
  const SkyObjectSheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.facts,
    required this.articleTitles,
    this.onTrack,
    this.client,
  });

  final String title;
  final String subtitle;
  final String facts;
  final List<String> articleTitles;
  final VoidCallback? onTrack;
  final http.Client? client;

  @override
  State<SkyObjectSheet> createState() => _SkyObjectSheetState();
}

class _SkyObjectSheetState extends State<SkyObjectSheet> {
  static final Map<String, SkySummary> _cached = <String, SkySummary>{};
  late Future<SkySummary?> _summary = _read();

  Future<SkySummary?> _read() async {
    for (final String title in widget.articleTitles) {
      if (_cached[title] case final SkySummary summary) return summary;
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
      if (_cached.length >= 100) _cached.remove(_cached.keys.first);
      return _cached[title] = (text: text.trim(), source: source!);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => AstrSheet(
        title: widget.title,
        subtitle: widget.subtitle,
        closeIcon: Ionicons.close,
        onClose: () => Navigator.of(context).pop(),
        footer: widget.onTrack == null
            ? null
            : AstrGlassButton(
                icon: Ionicons.locate,
                label: 'Center and track',
                onPressed: () {
                  widget.onTrack!();
                  Navigator.of(context).pop();
                },
              ),
        children: <Widget>[
          Text(widget.facts, style: AstrText.body),
          FutureBuilder<SkySummary?>(
            future: _summary,
            builder:
                (BuildContext context, AsyncSnapshot<SkySummary?> snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const AstrStatus(
                    kind: AstrStatusKind.loading,
                    title: 'Loading Wikipedia description');
              }
              if (snapshot.hasError) {
                return AstrStatus(
                    kind: AstrStatusKind.unavailable,
                    title: 'Wikipedia unavailable',
                    actionLabel: 'Retry',
                    onAction: () => setState(() => _summary = _read()));
              }
              final SkySummary? summary = snapshot.data;
              if (summary == null) {
                return Text('No matching Wikipedia article',
                    style: AstrText.labelSm);
              }
              return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(summary.text, style: AstrText.body),
                    AstrGlassButton(
                        label: 'Wikipedia · CC BY-SA 4.0',
                        onPressed: () => launchUrl(summary.source)),
                  ]);
            },
          ),
        ],
      );
}
