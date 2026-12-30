import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import 'motion.dart';
import 'hexagon.dart';

/// The editor lays out once at full size. Only a translation, a rounded clip
/// and a fade change during flight, keeping the caret and text wrap stable.
class EntryRoute<T> extends PageRouteBuilder<T> {
  EntryRoute({
    required BuildContext source,
    required WidgetBuilder builder,
    this.hexagon = false,
    this.cover,
    this.fileTo,
  }) : origin = _bounds(source),
       reduced = MediaQuery.disableAnimationsOf(source),
       super(
         fullscreenDialog: true,
         transitionDuration: Duration.zero,
         reverseTransitionDuration: Duration.zero,
         pageBuilder: (context, _, _) =>
             RepaintBoundary(child: builder(context)),
       );

  Rect origin;
  final bool hexagon;

  /// The colour of the source, which grows with the page and melts away to show it.
  /// Without one the page fades in, see-through, which is slower to draw.
  final Color? cover;

  // the page flies as one picture, so it is not drawn anew for every frame
  final picture = SnapshotController();
  final BuildContext? Function(T?)? fileTo;
  bool filing = false;

  @override
  bool didPop(T? result) {
    final target = fileTo?.call(result);
    if (target != null && target.mounted && !reduced) {
      final rect = _bounds(target);
      if ((Offset.zero & MediaQuery.sizeOf(target)).contains(rect.center)) {
        origin = rect;
        filing = true;
      }
    }
    return super.didPop(result);
  }

  @override
  void dispose() {
    picture.dispose();
    super.dispose();
  }

  final bool reduced;
  double? release;
  double? dragPosition;
  double travel = 1;
  double dragStart = 0;
  double dragTop = 0;
  Simulation? vertical;

  // The clip and opacity use normalized progress. The top edge uses physical
  // pixels so grabbing a card near the top still follows the finger exactly.
  double top(double t) {
    final drag = dragPosition;
    if (drag != null) {
      final dy = dragTop + (dragStart - drag) * travel;
      if (dy < 0) return dy / (1 - dy / 48);
      return dy;
    }
    if (t == 1) return 0;
    final elapsed = controller!.lastElapsedDuration;
    if (vertical != null && elapsed != null) {
      return vertical!.x(
        elapsed.inMicroseconds / Duration.microsecondsPerSecond,
      );
    }
    return origin.top * (1 - t);
  }

  static Rect _bounds(BuildContext source) {
    final box = source.findRenderObject()! as RenderBox;
    final overlay = Navigator.of(source).overlay!.context.findRenderObject();
    return box.localToGlobal(Offset.zero, ancestor: overlay) & box.size;
  }

  @override
  Simulation createSimulation({required bool forward}) {
    final c = controller!;
    final end = forward ? 1.0 : 0.0;
    if (reduced) return CalmFade(c.value, end);
    if (!forward && release == null) {
      vertical = Motion.spring(
        Motion.smooth,
        top(c.value),
        origin.top,
        -c.velocity * origin.top,
      );
    }
    return Motion.spring(
      filing ? Motion.bouncy : Motion.smooth,
      c.value,
      end,
      release ?? c.velocity,
    );
  }

  void begin() {
    if (!isCurrent) return;
    final c = controller!;
    dragTop = top(c.value);
    dragStart = c.value;
    dragPosition = c.value;
    c.stop();
  }

  void move(double pixels) {
    if (dragPosition == null || !isCurrent) return;
    dragPosition = dragPosition! - pixels / travel;
    controller!.value = dragPosition!.clamp(.001, 1.0);
  }

  void finish(double pixelsPerSecond, {bool cancel = false}) {
    if (dragPosition == null || !isCurrent) return;
    final c = controller!;
    final y = top(c.value);
    dragPosition = null;
    final velocity = -pixelsPerSecond / travel;
    final dismiss =
        !cancel &&
        (pixelsPerSecond > 700 || (c.value < .65 && pixelsPerSecond >= 0));
    if (dismiss && popDisposition == RoutePopDisposition.pop) {
      vertical = Motion.spring(Motion.smooth, y, origin.top, pixelsPerSecond);
      release = velocity;
      navigator!.pop();
      return;
    }
    vertical = Motion.spring(Motion.smooth, y, 0, pixelsPerSecond);
    c.animateWith(Motion.spring(Motion.smooth, c.value, 1, velocity));
    // Keep unsaved-change and recording confirmation in the editor.
    if (dismiss) navigator!.maybePop();
  }

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (reduced || MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    final size = MediaQuery.sizeOf(context);
    travel = math.max(origin.top, size.height * .4);
    final t = animation.value;
    final rect = Rect.lerp(origin, Offset.zero & size, t)!;
    picture.allowSnapshotting = cover != null && !animation.isCompleted;
    final content = cover == null
        ? Opacity(opacity: t, child: child)
        : Stack(
            fit: StackFit.expand,
            children: [
              SnapshotWidget(controller: picture, mode: SnapshotMode.permissive, child: child),
              if (t < .6) IgnorePointer(child: ColoredBox(color: cover!.withValues(alpha: (1 - t / .6).clamp(0, 1)))),
            ],
          );
    final radius = 24 * (1 - t);
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: ColoredBox(
            color: const Color(0xff000000).withValues(alpha: .09 * t),
          ),
        ),
        Transform.translate(
          offset: Offset(rect.left, filing ? rect.top : top(t)),
          child: hexagon || filing
              ? ClipPath(
                  clipper: _CellReveal(rect.size, t),
                  child: content,
                )
              : ClipRRect(clipper: _Reveal(rect.size, radius), child: content),
        ),
      ],
    );
  }
}

class _Reveal extends CustomClipper<RRect> {
  const _Reveal(this.size, this.radius);
  final Size size;
  final double radius;
  @override
  RRect getClip(Size bounds) =>
      RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
  @override
  bool shouldReclip(_Reveal old) => size != old.size || radius != old.radius;
}

/// Dragging the toolbar leaves vertical scrolling and text selection alone.
class EntryHandle extends StatelessWidget {
  const EntryHandle({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final route = ModalRoute.of(context);
    if (route is! EntryRoute || MediaQuery.disableAnimationsOf(context)) {
      return child;
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onVerticalDragStart: (_) => route.begin(),
      onVerticalDragUpdate: (d) => route.move(d.delta.dy),
      onVerticalDragEnd: (d) => route.finish(d.primaryVelocity ?? 0),
      onVerticalDragCancel: () => route.finish(0, cancel: true),
      child: SizedBox(
        width: double.infinity,
        height: 48,
        child: Center(child: child),
      ),
    );
  }
}

class _CellReveal extends CustomClipper<Path> {
  const _CellReveal(this.size, this.progress);
  final Size size;
  final double progress;
  @override
  Path getClip(Size bounds) => hexPath(size, progress);
  @override
  bool shouldReclip(_CellReveal old) =>
      size != old.size || progress != old.progress;
}
