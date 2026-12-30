import 'package:flutter/painting.dart';
import 'package:intl/intl.dart';

import '../../core/emotions.dart';

/// One journal per list. IDs are opaque and timestamps are converted to local
/// calendar dates once, outside the gesture/paint path.
class CombEntry {
  const CombEntry({
    required this.id,
    required this.createdAt,
    required this.title,
    this.chosenMood,
    this.textMood,
    this.voiceMood,
    this.voice = false,
  });
  final String id;
  // a voice-only entry, played back right in the lists
  final bool voice;
  final DateTime createdAt;
  final String title;
  final String? chosenMood;
  final String? textMood;
  final String? voiceMood;

  String? get label {
    if (chosenMood != null) return chosenMood;
    if (textMood == null || textMood == voiceMood) return voiceMood;
    if (voiceMood == null) return textMood;
    return 'Words: $textMood · Voice: $voiceMood';
  }

  Color? get tint {
    if (chosenMood != null) return moodTint(chosenMood!);
    if (textMood == null) {
      return voiceMood == null ? null : moodTint(voiceMood!);
    }
    if (voiceMood == null) return moodTint(textMood!);
    return Color.lerp(moodTint(textMood!), moodTint(voiceMood!), .4);
  }
}

Color moodTint(String mood) => switch (emotionOf(mood)) {
  (pleasant: true, energetic: true, word: _, core: _) => const Color(0xffffd681),
  (pleasant: true, energetic: false, word: 'neutral', core: _) => const Color(0xffe6dece),
  (pleasant: true, energetic: false, word: _, core: _) => const Color(0xffabe0c8),
  (pleasant: false, energetic: false, word: _, core: _) => const Color(0xffafcdf0),
  (pleasant: false, energetic: true, core: 'mad', word: _) => const Color(0xffffafa1),
  (pleasant: false, energetic: true, word: _, core: _) => const Color(0xffcbb9ee),
  null => _olderTint(mood),
};

Color _olderTint(String mood) => switch (mood.toLowerCase()) {
  'happy' ||
  'cheerful' ||
  'joy' ||
  'excited' ||
  'grateful' ||
  'proud' ||
  'playful' ||
  'enthusiastic' ||
  'optimistic' => const Color(0xffffd681),
  'content' ||
  'calm' ||
  'supported' ||
  'secure' ||
  'accepted' ||
  'hopeful' ||
  'satisfied' ||
  'confident' => const Color(0xffabe0c8),
  'sad' ||
  'grief' ||
  'depressed' ||
  'hurt' ||
  'lonely' ||
  'isolated' ||
  'disappointed' ||
  'hopeless' => const Color(0xffafcdf0),
  'angry' ||
  'irritated' ||
  'annoyed' ||
  'furious' ||
  'enraged' ||
  'frustrated' ||
  'disgusted' => const Color(0xffffafa1),
  'anxious' ||
  'scared' ||
  'nervous' ||
  'afraid' ||
  'insecure' ||
  'terrified' ||
  'fear' => const Color(0xffcbb9ee),
  'neutral' => const Color(0xffe6dece),
  _ => const Color(0xffefc6d6),
};

enum CombLevel {
  days,
  weeks,
  months,
  years;

  DateTime bucket(DateTime d) => switch (this) {
    days => DateTime(d.year, d.month, d.day),
    weeks => DateTime(d.year, d.month, d.day - d.weekday + 1),
    months => DateTime(d.year, d.month),
    years => DateTime(d.year),
  };

  DateTime page(DateTime d, [int delta = 0]) => switch (this) {
    days => DateTime(d.year, d.month + delta),
    weeks => DateTime(d.year, 1 + 3 * ((d.month - 1) ~/ 3 + delta)),
    months => DateTime(d.year + delta),
    years => DateTime(d.year ~/ 10 * 10 + 10 * delta),
  };

  String heading(DateTime start) => switch (this) {
    days => DateFormat.yMMMM().format(start),
    weeks =>
      '${DateFormat.MMM().format(start)} – ${DateFormat.yMMM().format(DateTime(start.year, start.month + 2))}',
    months => '${start.year}',
    years => '${start.year} – ${start.year + 9}',
  };

  String short(DateTime d) => switch (this) {
    days => '${d.day}',
    weeks => DateFormat('d MMM').format(d),
    months => DateFormat.MMM().format(d),
    years => '${d.year}',
  };

  String long(DateTime d) => switch (this) {
    days => DateFormat.yMMMMEEEEd().format(d),
    weeks => 'Week of ${DateFormat.yMMMd().format(d)}',
    months => DateFormat.yMMMM().format(d),
    years => '${d.year}',
  };

  Iterable<DateTime> dates(DateTime focus) sync* {
    final end = page(focus, 1);
    var d = bucket(page(focus));
    while (d.isBefore(end)) {
      yield d;
      // Calendar arithmetic keeps DST boundaries out of week lengths.
      d = switch (this) {
        days => DateTime(d.year, d.month, d.day + 1),
        weeks => DateTime(d.year, d.month, d.day + 7),
        months => DateTime(d.year, d.month + 1),
        years => DateTime(d.year + 1),
      };
    }
  }
}

class CombGroup {
  final entries = <CombEntry>[];
  final labels = <String>{};
  int _tinted = 0;
  Color? tint;
  void add(CombEntry e) {
    entries.add(e);
    if (labels.length < 3 && e.label != null) labels.add(e.label!);
    final color = e.tint;
    if (color != null) {
      _tinted++;
      tint = tint == null ? color : Color.lerp(tint, color, 1 / _tinted);
    }
  }
}

class CombIndex {
  final groups = {
    for (final level in CombLevel.values) level: <DateTime, CombGroup>{},
  };
  CombIndex(List<CombEntry> entries) {
    final sorted = [...entries]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final e in sorted) {
      final local = e.createdAt.toLocal();
      for (final level in CombLevel.values) {
        groups[level]!.putIfAbsent(level.bucket(local), CombGroup.new).add(e);
      }
    }
  }
  CombGroup? at(CombLevel level, DateTime date) =>
      groups[level]![level.bucket(date)];
}
