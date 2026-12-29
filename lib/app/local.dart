import 'dart:io';

import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

import '../core/files.dart';
import 'ports.dart';
import '../guide/guide.dart';

/// The real app: journals and entries on disk under [root].
class LocalPorts implements AppPorts {
  LocalPorts._(this.journals, this.guide);

  static Future<LocalPorts> open(Directory root) async {
    final journals = FileJournals(root);
    const names = ['feelings', 'calm', 'cope', 'gratitude', 'kindness', 'progress', 'clarity', 'creative'];
    final builtIn = [
      for (final n in names) Pack.decode(await rootBundle.loadString('assets/packs/$n.beepack'), builtIn: true),
    ];
    return LocalPorts._(journals, LocalGuide(root, journals, builtIn));
  }

  @override
  final FileJournals journals;
  @override
  final LocalGuide guide;
  final _stores = <JournalId, FileJournalStore>{};
  @override
  bool get temporary => false;
  @override
  FileJournalStore store(JournalId journal) => _stores.putIfAbsent(journal, () => journals.store(journal));
  @override
  Future<bool> authenticate() async {
    try {
      return await LocalAuthentication().authenticate(localizedReason: 'Unlock this journal');
    } catch (_) {
      return false;
    }
  }
}
