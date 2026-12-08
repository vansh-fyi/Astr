// A header comment that says AstrTime.f21 must not rescue the lines below.
import 'package:flutter/widgets.dart';

class Bad extends StatelessWidget {
  const Bad({super.key});
  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      opacity: 1,
      child: AnimatedContainer(
        duration: Duration(seconds: 1),
        curve: const Cubic(0.1, 0.2, 0.3, 0.4),
      ),
    );
  }
}

final Tween<double> t = Tween(begin: 0, end: 1)..chain(CurveTween(curve: Curves.linear));
final int ms = Foo(milliseconds: 40).ms;
