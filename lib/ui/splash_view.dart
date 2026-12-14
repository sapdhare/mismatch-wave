import 'package:flutter/widgets.dart';

/// The full splash art, shown while the app starts, so the native logo screen flows into it without a flash.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) => const Directionality(
    textDirection: TextDirection.ltr,
    child: ColoredBox(
      color: Color(0xFF0D0A18),
      child: SizedBox.expand(
        child: Image(image: AssetImage('assets/splash.jpg'), fit: BoxFit.cover, gaplessPlayback: true),
      ),
    ),
  );
}
