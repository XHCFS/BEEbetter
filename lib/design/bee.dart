import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'waiting.dart';

/// The hand-drawn bee, one of `write`, `pencil`, `ride`, `streak`, `talk`, `glance`, `worried`,
/// `lock`, `jar` or `sleep`.
/// It is decoration, so screen readers skip it.
class Bee extends StatefulWidget {
  const Bee(this.name, {super.key, this.size = 120});
  final String name;
  final double size;

  static AssetImage picture(BuildContext context, String name) =>
      AssetImage('assets/bee/$name-${Theme.of(context).brightness.name}.png');

  @override
  State<Bee> createState() => _BeeState();
}

class _BeeState extends State<Bee> with SingleTickerProviderStateMixin {
  late final float = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  Animation<double>? arriving;
  bool hovered = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      float.stop();
    } else if (!hovered && arriving == null) {
      final page = ModalRoute.of(context)?.animation;
      if (page == null || page.isCompleted) return hover();
      page.addStatusListener(landed);
      arriving = page;
    }
  }

  // two slow hovers once its page has landed, then it rests for good
  void hover() {
    hovered = true;
    float.repeat(count: 2);
  }

  void landed(AnimationStatus status) {
    if (!status.isCompleted) return;
    arriving?.removeStatusListener(landed);
    arriving = null;
    hover();
  }

  @override
  void dispose() {
    arriving?.removeStatusListener(landed);
    float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = Image(
      image: Bee.picture(context, widget.name),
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
