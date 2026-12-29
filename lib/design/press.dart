import 'package:flutter/widgets.dart';

import 'motion.dart';

/// Does not compete with scrolling, keyboard activation or the child's tap
/// recognizer. Spring back as soon as the pointer starts scrolling away.
class Press extends StatefulWidget {
  const Press({super.key, required this.builder});
  final WidgetBuilder builder;
  @override
  State<Press> createState() => _PressState();
}

class _PressState extends State<Press> with SingleTickerProviderStateMixin {
  late final scale = AnimationController.unbounded(vsync: this, value: 1);
  int? pointer;
  Offset? start;

  void release(int id) {
    if (id != pointer) return;
    pointer = null;
    scale.animateWith(
      Motion.spring(Motion.snappy, scale.value, 1, scale.velocity),
    );
  }

  @override
  void dispose() {
    scale.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (e) {
        if (reduced || pointer != null) return;
        pointer = e.pointer;
        start = e.position;
        scale.animateTo(Motion.pressedScale, duration: Motion.press);
      },
      onPointerMove: (e) {
        if (e.pointer == pointer && (e.position - start!).distance > 12) {
          release(e.pointer);
        }
      },
      onPointerUp: (e) => release(e.pointer),
      onPointerCancel: (e) => release(e.pointer),
      child: ScaleTransition(
        scale: reduced ? const AlwaysStoppedAnimation(1.0) : scale,
        child: Builder(builder: widget.builder),
      ),
    );
  }
}
