import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../ai/meaning.dart';
import '../ai/model.dart';
import '../ai/speech.dart';
import '../ai/text_mood.dart';
import '../ai/voice_mood.dart';
import '../core/files.dart';
import 'ports.dart';
import '../guide/guide.dart';

/// The real app: journals and entries on disk under [root].
class LocalPorts implements AppPorts {
  LocalPorts._(this.journals, this.guide, this.speech);

  late final _mood = _Once(() async => TextMood(await _model('text/emotion'), await _vocab()));
  late final _voice = _Once(() async => VoiceMood(await _model('voice/emotion')));
  late final _meaning = _Once(() async => Meaning(await _model('meaning/minilm'), await _vocab()));

  static Future<int> _model(String name) async =>
      openModel((await rootBundle.load('assets/models/$name.onnx')).buffer.asUint8List());
  static Future<String> _vocab() => rootBundle.loadString('assets/models/text/vocab.txt');

  static Future<LocalPorts> open(Directory root) async {
    final journals = FileJournals(root);
    const names = ['feelings', 'calm', 'cope', 'gratitude', 'kindness', 'progress', 'clarity', 'creative'];
    final builtIn = [
      for (final n in names) Pack.decode(await rootBundle.loadString('assets/packs/$n.beepack'), builtIn: true),
    ];
    return LocalPorts._(journals, LocalGuide(root, journals, builtIn), Speech(root));
  }

  @override
  final FileJournals journals;
  @override
  final LocalGuide guide;
  @override
  final Speech speech;
  final _stores = <JournalId, FileJournalStore>{};
  @override
  bool get temporary => false;
  @override
  FileJournalStore store(JournalId journal) => _stores.putIfAbsent(journal, () => journals.store(journal));
  @override
  Future<String?> readMood(String text) async {
    final mood = await _mood();
    return mood.read(text);
  }

  @override
  Future<String?> readVoiceMood(File wav) async {
    final voice = await _voice();
    return voice.read(await wav.readAsBytes());
  }

  @override
  Future<List<EntryId>> related(String query, List<EntrySummary> among) async {
    final meaning = await _meaning();
    return meaning.related(query, [for (final e in among) (e.id, '${e.title}\n${e.body}')]);
  }

  @override
  Future<bool> authenticate() async {
    try {
      return await LocalAuthentication().authenticate(localizedReason: 'Unlock this journal');
    } catch (_) {
      return false;
    }
  }
}

/// Opens something heavy on first use and shares it, trying again next time if that failed.
class _Once<T> {
  _Once(this.open);
  final Future<T> Function() open;
  Future<T>? _got;
  Future<T> call() => _got ??= open().onError<Object>((e, s) {
    _got = null;
    Error.throwWithStackTrace(e, s);
  });
}
