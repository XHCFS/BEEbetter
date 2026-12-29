import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app/prefs.dart';

class Appearance extends Notifier<ThemeMode> {
  @override
  ThemeMode build() => ThemeMode.values.asNameMap()[ref.read(prefsProvider).read('theme')] ?? ThemeMode.system;
  void select(ThemeMode mode) {
    state = mode;
    ref.read(prefsProvider).write('theme', mode.name);
  }
}

final appearanceProvider = NotifierProvider<Appearance, ThemeMode>(
  Appearance.new,
);
