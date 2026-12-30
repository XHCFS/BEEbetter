import 'dart:isolate';
import 'dart:typed_data';

import 'package:onnxruntime/onnxruntime.dart';

/// Opens a model in the background and returns its address, which any isolate can use.
/// Opening takes long enough to freeze the screen, and so does unpacking what a model returns.
/// A model that runs while the screen moves should keep to one of the [cores].
Future<int> openModel(Uint8List model, {int? cores}) => Isolate.run(() {
  OrtEnv.instance.init();
  final options = OrtSessionOptions();
  if (cores != null) options.setIntraOpNumThreads(cores);
  return OrtSession.fromBuffer(model, options).address;
});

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
