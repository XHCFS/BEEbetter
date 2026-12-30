import 'dart:math' as math;

import 'package:beebetter/features/capture/voice_disc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const middle = Offset(400, 300);
  final disc = GlobalKey<VoiceDiscState>();
  late double at, length;
  late List<String> told;
  late int ticks;

  Future<void> show(WidgetTester t, {double? level, bool calm = false, double loud = 1}) async {
    ticks = 0;
    told = [];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'HapticFeedback.vibrate') ticks++;
      return null;
    });
    await t.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: calm),
        child: VoiceDisc(
          key: disc,
          loud: (i) => i < length / .07 ? loud : null,
          at: () => at,
          length: length,
          level: level,
          onGrab: () => told.add('grab'),
          onTurn: (to) => at = to,
          onRest: () => told.add('rest'),
          onTap: () => told.add('tap'),
        ),
      ),
    ));
  }

  // a finger that goes around the middle, [turns] of the way around
  Future<TestGesture> wind(WidgetTester t, double turns, {Duration each = const Duration(milliseconds: 16)}) async {
    final g = await t.startGesture(middle + const Offset(0, -150));
    final steps = (turns.abs() * 60).ceil();
    for (var i = 1; i <= steps; i++) {
      await g.moveTo(middle + Offset.fromDirection(-math.pi / 2 + 2 * math.pi * turns * i / steps, 150), timeStamp: each * i);
      await t.pump(each);
    }
    return g;
  }

  // a finger that stands still for a moment before it lifts throws nothing
  Future<void> lift(WidgetTester t, TestGesture g) async {
    await t.pump(const Duration(milliseconds: 60));
    await g.up(timeStamp: const Duration(seconds: 9));
    await t.pumpAndSettle();
  }

  testWidgets('it follows the finger both ways, and more than once around', (t) async {
    (at, length) = (20, 60);
    await show(t);
    var g = await wind(t, 1.5);
    expect(at, closeTo(20 + 1.5 * VoiceDisc.turn, .01));
    await lift(t, g);
    g = await wind(t, -2);
    expect(at, closeTo(20 - .5 * VoiceDisc.turn, .01));
    await lift(t, g);
    expect(told, ['grab', 'rest', 'grab', 'rest']);
  });

  testWidgets('it stops at both ends', (t) async {
    (at, length) = (3, 5);
    await show(t);
    final g = await wind(t, -1);
    expect(at, 0);
    await lift(t, g);
    await wind(t, 1);
    expect(at, 5);
  });

  testWidgets('a throw carries on, slows down, and rests once', (t) async {
    (at, length) = (0, 600);
    await show(t);
    final g = await wind(t, .25);
    await g.up(timeStamp: const Duration(milliseconds: 16 * 15));
    final thrown = at;
    await t.pump(const Duration(milliseconds: 16));
    expect(told, ['grab']);
    await t.pumpAndSettle();
    expect(at, greaterThan(thrown + 3));
    expect(told, ['grab', 'rest']);
  });

  testWidgets('a finger catches a coasting disc', (t) async {
    (at, length) = (0, 600);
    await show(t);
    final g = await wind(t, .25);
    await g.up(timeStamp: const Duration(milliseconds: 16 * 15));
    await t.pump(const Duration(milliseconds: 100));
    final catching = await t.startGesture(middle + const Offset(150, 0));
    final caught = at;
    await t.pump(const Duration(milliseconds: 300));
    expect(at, caught);
    await catching.up();
    await t.pumpAndSettle();
    // catching is not a tap, which would start playing
    expect(told, ['grab', 'rest']);
  });

  testWidgets('a coasting disc can be stopped where it is', (t) async {
    (at, length) = (0, 600);
    await show(t);
    final g = await wind(t, .25);
    await g.up(timeStamp: const Duration(milliseconds: 16 * 15));
    await t.pump(const Duration(milliseconds: 100));
    disc.currentState!.halt();
    final stopped = at;
    await t.pumpAndSettle();
    expect(at, stopped);
    expect(told, ['grab', 'rest']);
  });

  testWidgets('words are felt as they pass and silence is not', (t) async {
    (at, length) = (0, 60);
    await show(t);
    await wind(t, 1, each: const Duration(milliseconds: 40));
    expect(ticks, greaterThan(20));
    await t.pumpWidget(const SizedBox());
    (at, length) = (0, 60);
    await show(t, loud: 0);
    await wind(t, 1, each: const Duration(milliseconds: 40));
    expect(ticks, 0);
  });

  testWidgets('a brush does not end a recording, turning does', (t) async {
    (at, length) = (9, 9);
    await show(t, level: .5);
    final brush = await t.startGesture(middle + const Offset(0, -150));
    await brush.moveBy(const Offset(6, 0));
    await t.pump(const Duration(milliseconds: 500));
    await brush.up(timeStamp: const Duration(milliseconds: 500));
    expect(told, isEmpty);
    await wind(t, -.1);
    expect(told, ['grab']);
  });

  testWidgets('a hand that was there before a recording began ends it only by turning again', (t) async {
    (at, length) = (9, 9);
    await show(t);
    final g = await t.startGesture(middle + const Offset(0, -150));
    await g.moveBy(const Offset(-20, 0));
    expect(at, lessThan(9));
    await show(t, level: .5);
    await g.moveBy(const Offset(-4, 0));
    expect(told, isEmpty);
    await g.moveBy(const Offset(-8, 0));
    expect(told, ['grab']);
    await g.up(timeStamp: const Duration(seconds: 9));

    // lifting it does nothing either
    await show(t);
    final h = await t.startGesture(middle + const Offset(0, -150));
    await show(t, level: .5);
    await h.up();
    expect(told, isEmpty);
  });

  testWidgets('it fits any space', (t) async {
    (at, length) = (20, 60);
    for (final side in [0.0, 40.0, 63.0, 160.0, 1200.0]) {
      await t.pumpWidget(Center(
        child: SizedBox(width: side, height: side / 2 + 20, child: VoiceDisc(loud: (_) => 1, at: () => at, length: length)),
      ));
      await t.pump(const Duration(milliseconds: 16));
      expect(t.takeException(), isNull, reason: '$side wide');
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('it stays still for people who turned animations off, and still winds', (t) async {
    (at, length) = (20, 60);
    await show(t, calm: true);
    final g = await wind(t, -.5);
    expect(at, closeTo(20 - .5 * VoiceDisc.turn, .01));
    await g.up(timeStamp: const Duration(milliseconds: 500));
    await t.pump();
    expect(told, ['grab', 'rest']);
    expect(t.binding.hasScheduledFrame, isFalse);
  });
}
