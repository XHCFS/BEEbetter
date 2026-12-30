import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

/// Opens the model [read] gives, in the background, and returns its address, which any isolate can use.
/// Reading and opening take long enough to freeze the screen, and so does unpacking what a model returns.
/// A model that runs while the screen moves should keep to one of the [cores].
Future<int> openModel(Future<Uint8List> Function() read, {int? cores}) => Isolate.run(() async {
  final model = await read();
  OrtEnv.instance.init();
  final options = OrtSessionOptions();
  if (cores != null) options.setIntraOpNumThreads(cores);
  return OrtSession.fromBuffer(model, options).address;
});

/// Opens a model that ships in the app.
// rootBundle would unpack it on the thread that draws
// shortcut: only Android hands it over, write the same for iPhone when the app is built for it
Future<int> openAsset(String asset, {int? cores}) {
  final app = RootIsolateToken.instance!;
  return openModel(() async {
    BackgroundIsolateBinaryMessenger.ensureInitialized(app);
    final name = ByteData.sublistView(utf8.encode(asset));
    final model = await BackgroundIsolateBinaryMessenger.instance.send('beebetter/asset', name);
    if (model == null) throw StateError('No $asset');
    return Uint8List.sublistView(model);
  }, cores: cores);
}

/// Runs the model at [address] and frees everything but the plain numbers of its first output.
List<Object?> runModel(int address, Map<String, OrtValue> inputs) {
  final options = OrtRunOptions();
  final out = OrtSession.fromAddress(address).run(options, inputs);
  final value = out.first!.value as List;
  for (final v in [...inputs.values, ...out]) {
    v?.release();
  }
  options.release();
  return value;
}
