import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ports.dart';

class PromptPack {
  const PromptPack({
    required this.id,
    required this.name,
    required this.author,
    required this.description,
    required this.prompts,
    this.ordered = false,
    this.weekdays = const {},
    this.builtIn = false,
  });
  final String id, name, author, description;
  final List<String> prompts;
  final bool ordered, builtIn;
  final Set<int> weekdays;
}

// The decoder must be read-only. Add the exact reviewed snapshot on confirmation.
abstract interface class PackFiles {
  Future<PromptPack> preview(File file);
  Future<File> exportPack(String id);
}

abstract interface class PackLibrary {
  PackFiles? get files;
  Stream<List<PromptPack>> packs();
  Future<void> savePack(PromptPack pack);
}

final packsProvider = StreamProvider.autoDispose(
  (ref) => ref.watch(portsProvider).guide.packs(),
);
