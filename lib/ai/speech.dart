import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import '../core/files.dart' show asHeard, writeAtomic;

/// On-device transcription with whisper.cpp. Models are downloaded only when the person asks,
/// from the whisper.cpp repository, and are checked against a pinned size and SHA-256 before use.
/// Audio and text never leave the device.
class Speech {
  Speech(this.root);
  final Directory root;
  final _whisper = WhisperController();

  static const models = [
    (WhisperModel.tiny, 'Fast', 'Quick, less accurate'),
    (WhisperModel.base, 'Balanced', 'Good for most voices'),
    (WhisperModel.small, 'Most accurate', 'Slower on older phones'),
  ];

  /// Whisper language codes offered in settings, with auto detection first.
  static const languages = {
    'auto': 'Detect automatically',
    'en': 'English',
    'ar': 'Arabic',
    'fr': 'French',
    'de': 'German',
    'es': 'Spanish',
    'it': 'Italian',
    'pt': 'Portuguese',
    'tr': 'Turkish',
    'ru': 'Russian',
    'hi': 'Hindi',
    'zh': 'Chinese',
    'ja': 'Japanese',
    'ko': 'Korean',
  };

  File get _settings => File('${root.path}/speech.json');

  Future<({WhisperModel? model, String lang})> settings() async {
    try {
      final j = jsonDecode(await _settings.readAsString()) as Map;
      final model = WhisperModel.values.where((m) => m.name == j['model']).firstOrNull;
      final lang = languages.containsKey(j['lang']) ? j['lang'] as String : 'auto';
      return (model: model, lang: lang);
    } on Object {
      return (model: null, lang: 'auto');
    }
  }

  Future<void> choose(WhisperModel? model, String lang) =>
      writeAtomic(_settings, jsonEncode({'model': model?.name, 'lang': lang}));

  Future<bool> installed(WhisperModel m) async {
    final f = File(await _whisper.getPath(m));
    return await f.exists() && await f.length() == m.sizeBytes;
  }

  /// Downloads and verifies [m], then makes it the model used for new voice notes.
  Future<void> download(WhisperModel m) async {
    await _whisper.downloadModel(m);
    await choose(m, (await settings()).lang);
  }

  Future<void> remove(WhisperModel m) async {
    final f = File(await _whisper.getPath(m));
    if (await f.exists()) await f.delete();
    final s = await settings();
    if (s.model == m) await choose(null, s.lang);
  }

  /// Whether a model is downloaded and chosen, so voice notes can be written out.
  Future<bool> ready() async {
    final model = (await settings()).model;
    return model != null && await installed(model);
  }

  /// The words in [wav], or null when no model is installed or nothing was said. Throws when it can't be read.
  Future<String?> transcribe(File wav) async {
    final heard = asHeard(wav, await getTemporaryDirectory());
    final words = await _words(await heard.exists() ? heard : wav);
    // stays when that failed, for the next try
    if (await heard.exists()) await heard.delete();
    return words;
  }

  Future<String?> _words(File wav) async {
    if (!await ready()) return null;
    final s = await settings();
    final model = s.model!;
    final result = await _whisper.transcribe(model: model, audioPath: wav.path, lang: s.lang);
    if (result == null) throw StateError('whisper failed');
    final text = result.transcription.text.trim();
    // whisper marks stretches without speech like [BLANK_AUDIO] or (silence)
    final words = text.replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*\)'), '').trim();
    return words.isEmpty ? null : words;
  }
}
