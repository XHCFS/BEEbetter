import 'dart:ui';
import 'dart:math' as math;

/// Point-up cell. Split each side at its midpoint so the same vertices can
/// unfold into a rectangle without rotating or distorting the contents.
Path hexPath(Size size, double progress) {
  final w = size.width, h = size.height;
  final a = .25 * (1 - progress);
  final points = [
    Offset(w / 2, 0),
    Offset(w, h * a),
    Offset(w, h * (1 - a)),
    Offset(w / 2, h),
    Offset(0, h * (1 - a)),
    Offset(0, h * a),
  ];
  final path = Path();
  final rounding = math.min(8 + progress * 14, math.min(w, h) * .18);
  for (int i = 0; i < 6; i++) {
    final p = points[i];
    final before = points[(i + 5) % 6] - p;
    final after = points[(i + 1) % 6] - p;
    final start = p + before * (rounding / before.distance);
    final end = p + after * (rounding / after.distance);
    if (i == 0) {
      path.moveTo(start.dx, start.dy);
    } else {
      path.lineTo(start.dx, start.dy);
    }
    path.quadraticBezierTo(p.dx, p.dy, end.dx, end.dy);
  }
  return path..close();
}
