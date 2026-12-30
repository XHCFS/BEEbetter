import 'package:material_ui/material_ui.dart';

import 'motion.dart';

/// Lights a row or button up whole the moment it is tapped and lets it fade.
/// The usual highlight fades in first, so a quick tap is over before it shows.
class Touch extends InteractiveInkFeatureFactory {
  const Touch();

  @override
  InteractiveInkFeature create({
    required MaterialInkController controller,
    required RenderBox referenceBox,
    required Offset position,
    required Color color,
    required TextDirection textDirection,
    bool containedInkWell = false,
    RectCallback? rectCallback,
    BorderRadius? borderRadius,
    ShapeBorder? customBorder,
    double? radius,
    VoidCallback? onRemoved,
  }) => _Light(
    controller: controller,
    referenceBox: referenceBox,
    color: color,
    customBorder: customBorder,
    onRemoved: onRemoved,
    direction: textDirection,
    corners: borderRadius ?? BorderRadius.zero,
    area: rectCallback ?? () => Offset.zero & referenceBox.size,
  );
}

class _Light extends InteractiveInkFeature {
  _Light({
    required super.controller,
    required super.referenceBox,
    required super.color,
    super.customBorder,
    super.onRemoved,
    required this.direction,
    required this.corners,
    required this.area,
  }) {
    controller.addInkFeature(this);
  }

  final TextDirection direction;
  final BorderRadius corners;
  final RectCallback area;
  late final light = AnimationController(vsync: controller.vsync, duration: Motion.settle, value: 1)
    ..addListener(controller.markNeedsPaint)
    ..addStatusListener((s) => s.isDismissed ? dispose() : null);

  @override
  void confirm() => light.reverse();

  @override
  void cancel() => light.reverse();

  @override
  void dispose() {
    light.dispose();
    super.dispose();
  }

  @override
  void paintFeature(Canvas canvas, Matrix4 transform) => paintInkCircle(
    canvas: canvas,
    transform: transform,
    paint: Paint()..color = color.withValues(alpha: color.a * light.value),
    center: area().center,
    radius: area().longestSide,
    textDirection: direction,
    customBorder: customBorder,
    borderRadius: corners,
    clipCallback: area,
  );
}
