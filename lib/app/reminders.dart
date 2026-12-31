import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../habit/streaks.dart' show streak;
import 'ports.dart';

typedef Reminder = ({int id, DateTime at, String title, String body});

/// The reminders for the coming week: none on a day already written, none for plain journals.
/// Planned again every time the app is left, so a week away lets them lapse instead of piling up.
List<Reminder> plan(List<(JournalInfo, List<EntrySummary>)> journals, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  final out = <Reminder>[];
  for (final (i, (journal, entries)) in journals.indexed) {
    final s = journal.settings;
    if (s.plain || !s.enabled(Habit.reminders)) continue;
    final days = {for (final e in entries) DateTime(e.createdAt.toLocal().year, e.createdAt.toLocal().month, e.createdAt.toLocal().day)};
    final last = days.isEmpty ? null : days.reduce((a, b) => a.isAfter(b) ? a : b);
    final run = streak(entries.map((e) => e.createdAt), now).days;
    final body = last != null && today.difference(last).inDays >= 3
        ? 'No pressure. A few words whenever you’re ready.'
        : s.enabled(Habit.journal) && run >= 2
            ? 'One sentence keeps your $run-day streak going.'
            : s.enabled(Habit.daily)
                ? 'Today’s prompts are ready when you are.'
                : 'A minute to write?';
    for (var d = 0; d < 7; d++) {
      final day = today.add(Duration(days: d));
      if (days.contains(day)) continue;
      for (final (slot, minutes) in [s.reminder, ?s.evening].indexed) {
        final at = DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
        if (at.isAfter(now)) out.add((id: i * 100 + d * 2 + slot, at: at, title: s.name, body: body));
      }
    }
  }
  return out;
}

final _notes = FlutterLocalNotificationsPlugin();
var _ready = false;
// null until the first plan, as an earlier run may have left some
List<Reminder>? _set;

Future<void> _open() async {
  if (_ready) return;
  await _notes.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher_foreground'),
      iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
    ),
  );
  _ready = true;
}

/// Asks to show reminders, once someone turns them on.
Future<void> allowReminders() async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  await _open();
  await _notes.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.requestNotificationsPermission();
  await _notes.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(alert: true);
}

/// Replaces every scheduled reminder with this week's plan. Only phones can schedule.
Future<void> reschedule(AppPorts ports) async {
  if (!Platform.isAndroid && !Platform.isIOS) return;
  final journals = await ports.journals.watch().first;
  final reminders = plan([
    for (final j in journals) (j, await ports.store(j.id).watch((text: '')).first),
  ], DateTime.now());
  if (listEquals(reminders, _set)) return;
  await _open();
  // one still showing has done its job once the app was opened
  for (final n in await _notes.getActiveNotifications()) {
    if (n.id case final id?) await _notes.cancel(id: id);
  }
  const details = NotificationDetails(
    android: AndroidNotificationDetails('reminders', 'Writing reminders', importance: Importance.defaultImportance),
    iOS: DarwinNotificationDetails(),
  );
  for (final r in reminders) {
    await _notes.zonedSchedule(
      id: r.id,
      // a local wall-clock time turned into its exact instant, daylight saving included
      scheduledDate: tz.TZDateTime.from(r.at, tz.UTC),
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: r.title,
      body: r.body,
    );
  }
  // the ones no longer planned go last, as Android may stop the app in the middle and would leave none
  final planned = {for (final r in reminders) r.id};
  for (final old in await _notes.pendingNotificationRequests()) {
    if (!planned.contains(old.id)) await _notes.cancel(id: old.id);
  }
  _set = reminders;
}
