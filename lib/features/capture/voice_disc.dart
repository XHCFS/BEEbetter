import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart' show VelocityTracker;
import 'package:flutter/scheduler.dart' show SchedulerBinding, Ticker;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:material_ui/material_ui.dart';

import '../../design/hexagon.dart';
import '../../design/tokens.dart';
import 'draft.dart';

/// A voice note as a disc that turns under a needle, with the voice pressed into its groove as honey.
/// It turns by itself while recording or playing, and by hand to wind back and forth.
class VoiceDisc extends StatefulWidget {
  const VoiceDisc({
    super.key,
    required this.loud,
    required this.at,
    required this.length,
    this.running = false,
    this.level,
    this.written,
    this.onGrab,
    this.onTurn,
    this.onRest,
    this.onTap,
    this.child,
  });

  /// How loud a [beat] is, from 0 to 1, or null where nothing is recorded.
  final double? Function(int beat) loud;

  /// The seconds under the needle, asked before every frame, and the seconds in all.
  final double Function() at;
  final double length;

  /// Whether the sound is moving.
  final bool running;

  /// How loud it is right now, null when not recording.
  final double? level;

  /// The first [beat] not recorded over yet, null when not recording.
  final int? written;

  /// Told when a hand stops the disc, where it winds to, and when it is let go and has come to rest.
  final VoidCallback? onGrab, onRest;
  final ValueChanged<double>? onTurn;

  /// A tap ends a grab without a rest.
  final VoidCallback? onTap;

  /// Sits still in the middle.
  final Widget? child;

  /// Seconds in one cell, and cells in one turn. The half cell makes the turns interlock like a comb.
  static const cell = .25, cells = 48.5, turn = cell * cells;

  @override
  State<VoiceDisc> createState() => VoiceDiscState();
}

class VoiceDiscState extends State<VoiceDisc> with SingleTickerProviderStateMixin {
  late final Ticker ticker = createTicker(tick);
  final moved = ValueNotifier(0);
  final shape = _DiscPainter.hexagon();
  Duration last = Duration.zero;

  // the seconds under the needle as drawn, and how fast they pass, so the disc has weight when it starts and stops
  late double at = widget.at();
  double speed = 0;
  // how far it is pushed past either end, in seconds, and how fast that springs back
  double strain = 0, snap = 0;
  // how loud it looks, how firmly a hand holds it, and whether the needle is down
  double glow = 0, held = 0, down = 0;

  // the finger on the disc: where and when it came down, and where it is now
  int? finger;
  Offset came = Offset.zero, place = Offset.zero;
  Duration since = Duration.zero;
  bool strayed = false;
  VelocityTracker? throwing;

  // where the hand has wound to, which may be past an end
  double wound = 0;
  bool hand = false, coasting = false, caught = false;
  Duration ticked = Duration.zero;

  bool get calm => MediaQuery.disableAnimationsOf(context);

  @override
  void didUpdateWidget(VoiceDisc oldWidget) {
    super.didUpdateWidget(oldWidget);
    // a hand that was there before a recording began ends it only by turning again
    if (widget.level != null && oldWidget.level == null) {
      hand = strayed = false;
      caught = true;
      came = place;
    }
    move();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    move();
  }

  void move() {
    if (calm) {
      if (!hand) at = widget.at();
      moved.value++;
    } else if (!ticker.isActive) {
      last = Duration.zero;
      ticker.start();
    }
  }

  void tick(Duration now) {
    // a late frame may not throw the disc
    final dt = math.min(.04, (now - last).inMicroseconds / 1e6);
    last = now;
    double ease(double from, double to, double rate) => (to - from).abs() < .001 ? to : to + (from - to) * math.exp(-dt * rate);
    final loud = widget.level ?? 0;
    glow = ease(glow, loud, loud > glow ? 26 : 9);
    held = ease(held, finger == null ? 0 : 1, 18);
    final touches = widget.running || hand || coasting ? 1.0 : 0.0;
    down = ease(down, touches, 16);
    if (coasting) {
      speed *= math.exp(-dt * 1.9);
      wind(speed * dt);
      if (wound != at) {
        // the rest of the throw goes into the stop at the end
        snap = speed * .3;
        rest();
      } else if (speed.abs() < .8) {
        rest();
      }
    } else if (!hand) {
      speed = ease(speed, widget.running ? 1 : 0, 10);
      at += speed * dt;
      // a far jump shows only its last two turns
      final to = widget.at(), left = to - at;
      if (left.abs() > 2 * VoiceDisc.turn) at = to - left.sign * 2 * VoiceDisc.turn;
      at = ease(at, to, 8);
    }
    if (!hand) {
      snap += (-strain * 260 - snap * 22) * dt;
      strain += snap * dt;
      if (strain.abs() < .001 && snap.abs() < .01) strain = snap = 0;
    }
    moved.value++;
    final still = !hand && !coasting && !widget.running && speed == 0 && at == widget.at();
    if (still && strain == 0 && glow == 0 && held == 0 && down == touches) ticker.stop();
  }

  void wind(double by) {
    final before = at;
    wound += by;
    at = wound.clamp(0, widget.length);
    final past = (wound - at).abs();
    // it gives way less the further it is pushed
    if (hand && !calm) strain = (wound - at).sign * (1 - 1 / (past * .5 + 1));
    moved.value++;
    if (at == before) return;
    feel(before);
    widget.onTurn?.call(at);
  }

  // words are felt as they pass the needle and silence is not, unless the microphone would hear the phone tick
  void feel(double before) {
    if (widget.level != null) return;
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp, k = at ~/ VoiceDisc.cell;
    if (wound != at) {
      HapticFeedback.mediumImpact();
    } else if (k != before ~/ VoiceDisc.cell && now - ticked > const Duration(milliseconds: 28) && (found(k) ?? 0) > .3) {
      ticked = now;
      HapticFeedback.selectionClick();
    }
  }

  /// The loudest moment in cell [k], null when nothing is recorded there.
  double? found(int k) {
    double? most;
    final to = ((k + 1) * VoiceDisc.cell * rate / beat).round(), coming = k * VoiceDisc.cell > at, written = widget.written;
    for (var i = (k * VoiceDisc.cell * rate / beat).round(); k >= 0 && i < to; i++) {
      // the newest sound is there a moment before the needle is, and shows only once it has passed
      if (written != null && coming == i < written) continue;
      final loud = widget.loud(i);
      if (loud != null) most = math.max(most ?? 0, loud);
    }
    return most;
  }

  void grab() {
    if (hand) return;
    hand = true;
    // the note was already told about the hand that let a coasting disc go
    if (!coasting) widget.onGrab?.call();
    coasting = false;
    speed = 0;
    wound = at;
  }

  void rest() {
    hand = coasting = false;
    speed = 0;
    widget.onRest?.call();
  }

  /// Stops a thrown disc where it is.
  void halt() {
    if (coasting) rest();
  }

  void touch(PointerDownEvent e, Offset middle) {
    if (finger != null || widget.onTurn == null) return;
    finger = e.pointer;
    came = place = e.localPosition;
    since = e.timeStamp;
    strayed = false;
    caught = coasting;
    throwing = VelocityTracker.withKind(e.kind)..addPosition(e.timeStamp, e.localPosition);
    // a finger holds the disc at once, but a recording goes on until it is really turned, so a brush can't end one
    if (widget.level == null) grab();
    move();
  }

  void slide(PointerMoveEvent e, Offset middle) {
    if (e.pointer != finger) return;
    throwing!.addPosition(e.timeStamp, e.localPosition);
    final from = (place - middle).direction, spoke = e.localPosition - middle;
    place = e.localPosition;
    strayed |= (place - came).distance > 10;
    if (!hand) {
      if (strayed) grab();
      return;
    }
    // so close to the middle the slightest move would be a whole turn
    if (spoke.distance < 24) return;
    wind(((spoke.direction - from + 3 * math.pi) % (2 * math.pi) - math.pi) / (2 * math.pi) * VoiceDisc.turn);
  }

  void up(PointerEvent e, Offset middle) {
    if (e.pointer != finger) return;
    finger = null;
    move();
    final let = e is PointerUpEvent;
    if (let && !strayed && !caught && e.timeStamp - since < const Duration(milliseconds: 350)) {
      hand = false;
      widget.onTap?.call();
      return;
    }
    if (!hand) return;
    final spoke = e.localPosition - middle, v = throwing!.getVelocity().pixelsPerSecond;
    // the part of the throw that goes around the disc
    final around = (spoke.dx * v.dy - spoke.dy * v.dx) / math.max(1600, spoke.distanceSquared);
    speed = (around / (2 * math.pi) * VoiceDisc.turn).clamp(-80, 80);
    if (!let || calm || strain != 0 || speed.abs() < 2) return rest();
    hand = false;
    coasting = true;
  }

  @override
  void dispose() {
    ticker.dispose();
    moved.dispose();
    shape.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark, ink = theme.colorScheme.onSurface;
    final plate = theme.colorScheme.surfaceContainerLow;
    return LayoutBuilder(
      builder: (_, box) {
        final wide = math.min(420.0, box.biggest.shortestSide), middle = Offset(wide / 2, wide / 2);
        return Center(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) => touch(e, middle),
            onPointerMove: (e) => slide(e, middle),
            onPointerUp: (e) => up(e, middle),
            onPointerCancel: (e) => up(e, middle),
            child: SizedBox.square(
              dimension: wide,
              // it moves every frame, the page around it doesn't
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _DiscPainter(
                    this,
                    dots: MediaQuery.devicePixelRatioOf(context),
                    plate: plate,
                    shade: dark ? const Color(0x00000000) : const Color(0x24000000),
                    rim: ink.withValues(alpha: dark ? .22 : .16),
                    sheen: dark ? const Color(0x14ffffff) : const Color(0x0b000000),
                    wax: ink.withValues(alpha: dark ? .1 : .055),
                    ahead: ink.withValues(alpha: dark ? .3 : .22),
                    pale: dark ? const Color(0xfff2b03a) : const Color(0xffffcf70),
                    rich: dark ? const Color(0xffffc44d) : BeeTheme.honey,
                    needle: widget.level == null ? ink : const Color(0xffff3b30),
                  ),
                  child: Center(
                    child: SizedBox(
                      width: 1.6 * _DiscPainter.hub(wide),
                      child: FittedBox(fit: BoxFit.scaleDown, child: widget.child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DiscPainter extends CustomPainter {
  _DiscPainter(
    this.disc, {
    required this.dots,
    required this.plate,
    required this.shade,
    required this.rim,
    required this.sheen,
    required this.wax,
    required this.ahead,
    required this.pale,
    required this.rich,
    required this.needle,
  }) : super(repaint: disc.moved);
  final VoiceDiscState disc;
  // screen dots in one unit of length
  final double dots;
  final Color plate, shade, rim, sheen, wax, ahead, pale, rich, needle;

  // what is kept free around the disc for the needle and the shadow, and between its rim and the groove
  static const _around = 14.0, _rim = 17.0;

  /// How far the room for the time reaches from the middle of a disc this [wide].
  static double hub(double wide) => (.4 * (wide / 2 - _around - _rim)).clamp(0, 58);

  // each turn lies one row of cells inside the last, and rows get narrower with the cells, so the comb stays closed
  static final _inward = 2 * math.pi / VoiceDisc.cells * math.sqrt(3) / 2;

  // one white cell, drawn many times over in a single call, as hundreds of outlines a frame would be slow
  // it comes in three sizes, so the small ones near the middle stay sharp
  static const _side = 72.0, _tall = _side * 1.1547, _border = 2.0, _sizes = 3;
  static ui.Image hexagon() {
    final record = ui.PictureRecorder(), canvas = Canvas(record), shape = hexPath(const Size(_side, _tall), 0);
    for (var i = 0; i < _sizes; i++) {
      canvas
        ..save()
        ..translate(_left(i) + _border, _border)
        ..scale(1 / (1 << i))
        ..drawPath(shape, Paint()..color = const Color(0xffffffff))
        ..restore();
    }
    final picture = record.endRecording();
    final image = picture.toImageSync(_left(_sizes).ceil(), (_tall + 2 * _border).ceil());
    picture.dispose();
    return image;
  }

  // where the size after [i] halvings starts in the image
  static double _left(int i) => 2 * _side * (1 - 1 / (1 << i)) + 2 * _border * i;

  static Float32List _places = Float32List(0), _pieces = Float32List(0);
  static Int32List _colors = Int32List(0);

  @override
  void paint(Canvas canvas, Size size) {
    final now = disc.at + disc.strain, middle = size.center(Offset.zero);
    // it swells a little with the voice and gives a little under a hand
    final outer = (size.width / 2 - _around) * (1 + .012 * disc.glow - .012 * disc.held), edge = outer - _rim;
    final hub = _DiscPainter.hub(size.width);
    // a sliver of a split screen has no room for a disc
    if (hub == 0) return;
    final spun = now / VoiceDisc.turn * 2 * math.pi;

    canvas
      ..drawCircle(
        middle.translate(0, 5 - 3 * disc.held),
        outer,
        Paint()
          ..color = shade
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 11 - 4 * disc.held),
      )
      ..drawCircle(middle, outer, Paint()..color = plate);

    // light that stays where it is while the disc turns under it
    final none = sheen.withValues(alpha: 0);
    canvas.drawCircle(
      middle,
      outer,
      Paint()
        ..shader = ui.Gradient.sweep(
          middle,
          [sheen, none, none, sheen, none, none, sheen],
          const [0, .12, .38, .5, .62, .88, 1],
          TileMode.clamp,
          0,
          2 * math.pi,
          (Matrix4.translationValues(middle.dx, middle.dy, 0)
                ..rotateZ(-.7)
                ..translateByDouble(-middle.dx, -middle.dy, 0, 1))
              .storage,
        ),
    );

    // notches around the rim, so the turning shows even before anything is said
    final notch = Paint()
      ..color = rim
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawPoints(ui.PointMode.lines, [
      for (var i = 0; i < 72; i++)
        for (final far in [outer - (i % 6 == 0 ? 7.5 : 5.5), outer - 3]) middle + Offset.fromDirection(spun + i * math.pi / 36, far),
    ], notch);

    final first = (now / VoiceDisc.cell).floor();
    final behind = (math.log(edge / hub) / _inward * VoiceDisc.cells).floor();
    final front = (VoiceDisc.cells * .42).floor(), most = 2 * (behind + front + 1);
    if (_colors.length < most) {
      _places = Float32List(4 * most);
      _pieces = Float32List(4 * most);
      _colors = Int32List(most);
    }
    var n = 0;
    void cell(double turned, double radius, double wide, Color color) {
      var size = 0;
      while (size < _sizes - 1 && wide * dots <= _side / (2 << size)) {
        size++;
      }
      final side = _side / (1 << size), tall = _tall / (1 << size);
      _pieces[4 * n] = _left(size);
      _pieces[4 * n + 2] = _left(size) + side + 2 * _border;
      _pieces[4 * n + 3] = tall + 2 * _border;
      final scale = wide / side, cos = math.cos(turned) * scale, sin = math.sin(turned) * scale;
      final x = side / 2 + _border, y = tall / 2 + _border;
      _places[4 * n] = cos;
      _places[4 * n + 1] = sin;
      _places[4 * n + 2] = middle.dx + math.sin(turned) * radius - cos * x + sin * y;
      _places[4 * n + 3] = middle.dy - math.cos(turned) * radius - sin * x - cos * y;
      _colors[n++] = color.toARGB32();
    }

    for (var k = first - behind; k <= first + front; k++) {
      // how many turns ago this cell passed the needle, below zero when it is still to come
      final ago = (now - (k + .5) * VoiceDisc.cell) / VoiceDisc.turn;
      final radius = edge * math.exp(-ago * _inward), turned = ago * 2 * math.pi;
      final room = 2 * math.pi * radius / VoiceDisc.cells;
      final there = ago < 0 ? (1 + ago / .42).clamp(0.0, 1.0) : ((radius - hub) / 22).clamp(0.0, 1.0);
      cell(turned, radius, room * .93, wax.withValues(alpha: wax.a * there));
      final loud = disc.found(k);
      if (loud == null) continue;
      final felt = disc.glow * math.exp(-ago.abs() * 16);
      final wide = room * (.26 + .67 * loud) * (1 + .1 * felt);
      // honey fills a cell as it passes the needle
      final passed = ((now - k * VoiceDisc.cell) / VoiceDisc.cell).clamp(0.0, 1.0);
      cell(
        turned,
        radius,
        passed > 0 ? wide * math.max(.3, passed) : wide,
        passed > 0 ? Color.lerp(pale, rich, loud)!.withValues(alpha: there) : ahead.withValues(alpha: ahead.a * there),
      );
    }
    canvas.drawRawAtlas(
      disc.shape,
      Float32List.sublistView(_places, 0, 4 * n),
      Float32List.sublistView(_pieces, 0, 4 * n),
      Int32List.sublistView(_colors, 0, n),
      BlendMode.modulate,
      null,
      Paint()..filterQuality = FilterQuality.low,
    );

    // the needle: a head at the rim and a fine point over the groove, a little off it while nothing moves
    final lift = 7 * (1 - disc.down), tip = middle.translate(0, -edge - lift), top = middle.dy - outer - lift;
    canvas
      ..drawLine(Offset(tip.dx, top - 4), tip.translate(0, 12), Paint()..color = needle..strokeWidth = 2..strokeCap = StrokeCap.round)
      ..drawLine(
        Offset(tip.dx, top - 8),
        Offset(tip.dx, top + 1),
        Paint()
          ..color = needle
          ..strokeWidth = 8 + 3 * disc.glow
          ..strokeCap = StrokeCap.round,
      );
  }

  @override
  bool shouldRepaint(_DiscPainter old) => old.wax != wax || old.needle != needle || old.dots != dots;
}
