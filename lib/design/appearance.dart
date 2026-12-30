import 'dart:async';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/prefs.dart';

class Appearance extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final mode = ThemeMode.values.asNameMap()[ref.read(prefsProvider).read('theme')] ?? ThemeMode.system;
    // a choice made before Android was told about it
    if (mode != ThemeMode.system) _launchIn(mode);
    return mode;
  }

  // Android draws the launch screen before the app runs, so it has to know the choice itself
  void _launchIn(ThemeMode mode) =>
      unawaited(const MethodChannel('beebetter/screen').invokeMethod<void>('theme', mode.name).catchError((_) {}));

  void select(ThemeMode mode) {
    state = mode;
    _launchIn(mode);
    ref.read(prefsProvider).write('theme', mode.name);
  }
}

final appearanceProvider = NotifierProvider<Appearance, ThemeMode>(
  Appearance.new,
);
