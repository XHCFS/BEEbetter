import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;

import 'ports.dart';
import 'prefs.dart';

/// The journal that is [open], or the one used last, as the prompt on the home screen is from that one.
JournalInfo? inUse(List<JournalInfo> all, Prefs prefs, [JournalId? open]) {
  final id = open ?? prefs.read('journal');
  return all.where((j) => j.id == id).firstOrNull ?? all.firstOrNull;
}

/// Reads what a journal's first page shows before it opens, so it opens finished.
/// Without a [journal] it takes the one used last, unless that one is locked.
/// Anything slow or broken is left to the pages, which load on their own and say what went wrong.
Future<void> warm(ProviderContainer scope, {JournalInfo? journal, Duration limit = const Duration(seconds: 2)}) async {
  // a provider only runs while it is listened to
  final held = <ProviderSubscription<Object?>>[];
  var late = false;
  Future<T> read<T>(ProviderListenable<Future<T>> future) {
    // past the limit nothing may start listening, since nobody would stop it
    if (late) throw StateError('too late');
    final h = scope.listen(future, (_, _) {});
    held.add(h);
    return h.read();
  }

  try {
    await () async {
      var open = journal;
      if (open == null) {
        open = inUse(await read(journalsProvider.future), scope.read(prefsProvider));
        if (open == null || open.settings.locked) return;
      }
      await Future.wait([
        read(entriesProvider(open.id).future),
        // asking for a set also settles it for the day, so only journals that show one ask
        if (open.settings.enabled(Habit.daily)) read(dailyProvider(open.id).future),
      ]);
    }().timeout(limit);
  } catch (_) {
    // the page opens either way
  }
  late = true;
  // by the end of the next frame the page listens on its own
  WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final h in held) {
      h.close();
    }
  });
}
