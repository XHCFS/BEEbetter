import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/files.dart' show writeAtomic;

/// How a mood is picked: six quick moods, the mood meter, or the feelings wheel.
enum MoodMethod { quick, meter, wheel, plutchik }

/// App-wide choices kept in prefs.json, in memory only when there is no file.
class Prefs {
  Prefs([this._file]);
  final File? _file;
  Map<String, Object?> _data = {};
  // writes run one after another so two quick changes never share the temporary file
  Future<void> _saved = Future.value();

  static Future<Prefs> open(Directory root) async {
    final prefs = Prefs(File('${root.path}/prefs.json'));
    try {
      prefs._data =
          jsonDecode(await prefs._file!.readAsString()) as Map<String, Object?>;
    } catch (_) {
      // a missing or damaged file means the defaults
    }
    return prefs;
  }

  String? read(String key) => switch (_data[key]) {
    final String v => v,
    _ => null,
  };

  Future<void> write(String key, String value) async {
    _data[key] = value;
    final f = _file;
    if (f == null) return;
    final text = jsonEncode(_data);
    await (_saved = _saved.then((_) => writeAtomic(f, text)));
  }
}

final prefsProvider = Provider<Prefs>((_) => Prefs());

class MoodMethodChoice extends Notifier<MoodMethod> {
  @override
  MoodMethod build() =>
      MoodMethod.values.asNameMap()[ref.read(prefsProvider).read('mood')] ??
      MoodMethod.quick;
  void select(MoodMethod m) {
    state = m;
    ref.read(prefsProvider).write('mood', m.name);
  }
}

final moodMethodProvider = NotifierProvider<MoodMethodChoice, MoodMethod>(
  MoodMethodChoice.new,
);
