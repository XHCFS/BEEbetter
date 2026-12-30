import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// A spinner that only fades in when something is truly slow, so quick loads never flash one.
class Waiting extends StatelessWidget {
  const Waiting({super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: const Duration(milliseconds: 900),
    curve: const Interval(.6, 1),
    builder: (_, t, child) => Opacity(opacity: t, child: child),
    child: const Center(child: CircularProgressIndicator()),
  );
}

/// Fades [child] in as it first appears, for parts of a page that are read a moment after it.
class FadeIn extends StatelessWidget {
  const FadeIn({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: 0.0, end: 1.0),
    duration: Motion.fadeIn,
    builder: (_, t, child) => Opacity(opacity: t, child: child),
    child: child,
  );
}

/// Fades a picture in once it is decoded, for `Image.frameBuilder`. One already in memory shows at once.
Widget fadeInPicture(BuildContext context, Widget child, int? frame, bool ready) => ready
    ? child
    : AnimatedOpacity(opacity: frame == null ? 0 : 1, duration: Motion.fadeIn, child: child);
