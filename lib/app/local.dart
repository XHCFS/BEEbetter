import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../ai/meaning.dart';
import '../ai/speech.dart';
import '../ai/text_mood.dart';
import '../ai/voice_mood.dart';
import '../core/files.dart';
import 'ports.dart';
import '../guide/guide.dart';

/// The real app: journals and entries on disk under [root].
class LocalPorts implements AppPorts {
  LocalPorts._(this.journals, this.guide, this.speech);

  TextMood? _mood;
  VoiceMood? _voice;
  Meaning? _meaning;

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
    _mood ??= TextMood(
      (await rootBundle.load('assets/models/text/emotion.onnx')).buffer.asUint8List(),
      await rootBundle.loadString('assets/models/text/vocab.txt'),
    );
    return _mood!.read(text);
  }

  @override
  Future<String?> readVoiceMood(File wav) async {
    _voice ??= VoiceMood((await rootBundle.load('assets/models/voice/emotion.onnx')).buffer.asUint8List());
    return _voice!.read(await wav.readAsBytes());
  }

  @override
  Future<List<EntryId>> related(String query, List<EntrySummary> among) async {
    _meaning ??= Meaning(
      (await rootBundle.load('assets/models/meaning/minilm.onnx')).buffer.asUint8List(),
      await rootBundle.loadString('assets/models/text/vocab.txt'),
    );
    return _meaning!.related(query, [for (final e in among) (e.id, '${e.title}\n${e.body}')]);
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
