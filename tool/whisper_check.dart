// Downloads the tiny Whisper model and transcribes one clip in the real Linux build, then exits.
// Run: flutter run -d linux -t tool/whisper_check.dart --dart-define=CLIP=/path/to/16k.wav
import 'dart:io';

import 'package:beebetter/ai/speech.dart';
import 'package:flutter/widgets.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final speech = Speech(await Directory.systemTemp.createTemp('bee-speech'));
  final watch = Stopwatch()..start();
  await speech.download(WhisperModel.tiny);
  stdout.writeln('downloaded in ${watch.elapsed}');
  watch.reset();
  final text = await speech.transcribe(File(const String.fromEnvironment('CLIP')));
  stdout.writeln('TRANSCRIPT: $text (${watch.elapsed})');
  exit(0);
}
