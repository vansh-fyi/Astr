import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fpdart/fpdart.dart';
import '../../../../core/design/astr_feedback.dart';
import '../../../../core/design/astr_glass.dart';
import '../../../../core/design/astr_layout.dart';
import '../../../../core/design/astr_roles.dart';
import '../../../../core/design/astr_screen.dart';
import '../../../../core/design/astr_spacing.dart';
import '../../../../core/error/failure.dart';
import '../providers/tos_provider.dart';

class ToSScreen extends ConsumerWidget {
  const ToSScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AstrScreen(
      underNavBar: false,
      body: Center(
          child: SingleChildScrollView(
              padding: const EdgeInsets.all(AstrSpace.f21),
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: AstrLayout.w377),
                  child: AstrGlassCard(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: AstrSpace.f21,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                        Text('Terms of Service',
                            style: AstrText.display(2),
                            textAlign: TextAlign.center),
                        Text(
                            'Astr is not liable for accidents or injuries.\n\nStargazing locations are suggestions only; verify safety yourself.',
                            style:
                                AstrText.body.copyWith(color: AstrRoles.muted),
                            textAlign: TextAlign.center),
                        AstrGlassButton(
                            label: 'I Agree',
                            onPressed: () async {
                              final Either<Failure, void> result = await ref
                                  .read(tosNotifierProvider.notifier)
                                  .accept();
                              // A failed write is told in the owner's words,
                              // never with the failure's own text; consent
                              // stays not given and nobody is moved.
                              if (result.isLeft() && context.mounted) {
                                showAstrToast(
                                    context, 'Couldn’t save your answer. Try again.',
                                    kind: AstrToastKind.error);
                              }
                            }),
                      ]))))));
}
