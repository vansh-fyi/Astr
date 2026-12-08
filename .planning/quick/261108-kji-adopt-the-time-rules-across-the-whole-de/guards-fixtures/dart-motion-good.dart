// Header prose: Duration(milliseconds: 200) and Curves.easeIn are named here only in a comment.
/// Doc comment: const Duration(seconds: 1) with Cubic(0.1, 0.2, 0.3, 0.4).
/* block: Curves.linear, milliseconds: 5 */
import 'package:flutter/widgets.dart';

class Good extends StatelessWidget {
  const Good({super.key});
  static const String note = 'Duration(milliseconds: 5) inside a string is text, not code';
  @override
  Widget build(BuildContext context) {
    final bool reduced = MediaQuery.of(context).disableAnimations;
    return AnimatedOpacity(
      duration: reduced ? Duration.zero : AstrTime.f21,
      curve: AstrCurves.orbitOut,
      opacity: 1,
      child: const SizedBox(),
    );
  }
}

// motion-allow: network timeout, not an interface motion
const Duration networkTimeout = Duration(seconds: 10);
