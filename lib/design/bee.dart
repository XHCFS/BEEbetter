import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'waiting.dart';

/// The hand-drawn bee, one of `write`, `ride` or `worried`.
/// It is decoration, so screen readers skip it.
class Bee extends StatefulWidget {
  const Bee(this.name, {super.key, this.size = 120});
  final String name;
  final double size;
  @override
  State<Bee> createState() => _BeeState();
}

class _BeeState extends State<Bee> with SingleTickerProviderStateMixin {
  late final float = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      float.stop();
    } else if (!float.isAnimating && float.value == 0) {
      // two slow hovers when it appears, then it rests
      float.repeat(count: 2);
    }
  }

  @override
  void dispose() {
    float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final image = Image.asset(
      'assets/bee/${widget.name}-${dark ? 'dark' : 'light'}.png',
      width: widget.size,
      height: widget.size,
      fit: BoxFit.contain,
      excludeFromSemantics: true,
      gaplessPlayback: true,
      frameBuilder: fadeInPicture,
    );
    return AnimatedBuilder(
      animation: float,
      child: image,
      // a slow hover, a few pixels up and down with a slight tilt
      builder: (_, child) {
        final t = float.value * 2 * math.pi;
        return Transform.translate(
          offset: Offset(0, 3 * math.sin(t)),
          child: Transform.rotate(angle: .025 * math.sin(t + 1), child: child),
        );
      },
    );
  }
}
