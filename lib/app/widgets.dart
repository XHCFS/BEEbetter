import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter/services.dart' show MethodChannel;

import 'ports.dart';

const _channel = MethodChannel('beebetter/widget');

/// Counts the taps on home screen widgets while the app is open.
final taps = ValueNotifier(0);

void listenForTaps() => _channel.setMethodCallHandler((_) async => taps.value++);

/// What a widget was tapped for, `record`, `write`, `prompt` or `speak`, told only once.
Future<String?> takeTap() => _channel.invokeMethod<String>('take').catchError((_) => null);

/// Leaves the prompts of the coming days on the home screen, which anyone can read, so a locked journal shows none.
Future<void> leavePrompts(Guide guide, JournalInfo journal) async {
  final settings = journal.settings, daily = settings.enabled(Habit.daily);
  final days = settings.locked || !daily ? const <String, String?>{} : await guide.ahead(journal.id);
  await _channel.invokeMethod<void>('keep', {
    'days': {for (final e in days.entries) e.key: e.value ?? 'Today’s set is complete. You can keep writing freely.'},
    'rest': settings.locked || daily ? 'Today’s prompt is waiting in the app.' : 'What’s on your mind?',
  });
}
