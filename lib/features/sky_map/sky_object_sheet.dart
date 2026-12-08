import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ionicons/ionicons.dart';

import '../../core/design/astr_feedback.dart';
import '../../core/design/astr_glass.dart';
import '../../core/design/astr_roles.dart';
import '../catalog/presentation/widgets/celestial_trivia_card.dart';

class SkyObjectSheet extends StatelessWidget {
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
  Widget build(BuildContext context) => AstrSheet(
        title: title,
        subtitle: subtitle,
        closeIcon: Ionicons.close,
        onClose: () => Navigator.of(context).pop(),
        footer: onTrack == null
            ? null
            : AstrGlassButton(
                icon: Ionicons.locate,
                label: 'Center and track',
                onPressed: () {
                  onTrack!();
                  Navigator.of(context).pop();
                },
              ),
        children: <Widget>[
          Text(facts, style: AstrText.body),
          CelestialTriviaCard(
            articleTitles: articleTitles,
            initiallyExpanded: true,
            client: client,
          ),
        ],
      );
}
