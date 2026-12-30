import 'dart:isolate';
import 'dart:math' show max, sqrt;

import 'package:intl/intl.dart';

import '../../app/ports.dart';
import '../../core/emotions.dart';
import '../../core/markdown.dart' show keepPlain, plainText;
import '../../guide/guide.dart' show isHeavy;
import '../../guide/safety.dart' show soundsLikeCrisis;

String? moodOf(EntrySummary e) => e.chosenMood ?? e.textMood ?? e.voiceMood;

const parts = ['Morning', 'Afternoon', 'Evening', 'Night'];
int partOf(DateTime t) => t.hour >= 5 && t.hour < 12
    ? 0
    : t.hour >= 12 && t.hour < 17
        ? 1
        : t.hour >= 17 && t.hour < 22
            ? 2
            : 3;

String capital(String s) => s[0].toUpperCase() + s.substring(1);

// shortcut: English only, other languages would show their small words until they get a list of their own
final _small = {
  ...'about above after again against also although always another around away back because been before being below between '
          'aren both came cannot come could couldn didn does doesn doing done don down during each else even ever every feel feeling feels felt '
          'few find first from gave get getting give goes going gone good got had hadn has hasn have haven having here hers herself himself into '
          'isn its itself just keep kept knew know last later least less let like liked little long look looked lot lots made make '
          'making many maybe might mine more most much must myself need needed never next nothing now off often once one only onto '
          'other others our ours over own past perhaps put quite rather really right said same saw say see seem seemed seems several '
          'should shouldn since some someone something sometimes soon still such take taken than that the their them then there these they '
          'thing things think thinking this those though thought through time times today together tomorrow tonight too took toward '
          'towards under until upon used using very want wanted was wasn way well went were weren what when where whether which while who '
          'whole whom whose why will wish with without won would wouldn yes yesterday yet you your yours yourself'
      .split(' '),
};

final _crisis = Expando<bool>();

/// Whether an entry sounds like a crisis, kept as the page asks more than once.
bool _sounds(EntrySummary e) => _crisis[e] ??= soundsLikeCrisis('${e.title} ${e.body}');

/// Goes through the words of [entries] in the background.
/// Insights and the list need them all, and a long journal takes long enough to freeze the screen.
Future<void> readAhead(List<EntrySummary> entries) async {
  final fresh = [for (final e in entries) if (_crisis[e] == null) e];
  // the few of one evening are read faster than handed over
  if (fresh.length < 8) return;
  for (final (i, (plain, crisis)) in (await _readAll(fresh)).indexed) {
    keepPlain(fresh[i].body, plain);
    _crisis[fresh[i]] = crisis;
  }
}

Future<List<(String, bool)>> _readAll(List<EntrySummary> entries) =>
    Isolate.run(() => [for (final e in entries) (plainText(e.body), _sounds(e))]);

/// Whether an entry was heavy, by its mood or by words that sound like a crisis, whatever mood they were given.
bool _hard(EntrySummary e) => isHeavy(moodOf(e)) || _sounds(e);

/// The words an entry is about: once each, without web addresses, small words or feelings.
/// An entry that sounds like a crisis gives none, so its words never come back as a pattern.
Set<String> _topics(EntrySummary e) => {
  if (!_sounds(e))
    for (final m in RegExp(r"[\p{L}]{4,}", unicode: true).allMatches('${e.title} ${plainText(e.body)}'.replaceAll(RegExp(r'(https?://|www\.)\S+'), ' ').toLowerCase()))
      if (!_small.contains(m[0]) && emotionOf(m[0]!) == null) m[0]!,
};

/// How far back the moods and feelings look. The longer ones count whole months, this one included.
enum Span {
  month('Month', 'Last 30 days'),
  half('6 months', 'Last 6 months'),
  year('Year', 'Last 12 months');

  const Span(this.label, this.title);
  final String label, title;
}

/// Closer words for the feelings that are easy to reach for.
const _closer = {
  'sad': 'lonely, hurt or disappointed',
  'happy': 'grateful, proud or relieved',
  'joyful': 'grateful, proud or playful',
  'angry': 'frustrated, hurt or jealous',
  'anxious': 'worried, overwhelmed or restless',
  'calm': 'content, relieved or safe',
  'tired': 'drained, bored or numb',
};

/// Whether two shares differ by more than chance would explain, so small or even histories claim nothing.
bool _apart((int, int) a, (int, int) b) {
  final all = (a.$1 + b.$1) / (a.$2 + b.$2);
  final gap = (a.$1 / a.$2 - b.$1 / b.$2).abs();
  return gap >= .25 && gap >= 2 * sqrt(all * (1 - all) * (1 / a.$2 + 1 / b.$2));
}

/// What the Insights tab shows, worked out from the entries alone.
class Findings {
  Findings(List<EntrySummary> all, this.now) {
    local = [for (final e in all) (e, e.createdAt.toLocal())]..sort((a, b) => b.$2.compareTo(a.$2));
    for (final (e, t) in local) {
      // counted in UTC, as a day the clocks change on is not 24 hours long, and never ahead of a clock set back
      final ago = max(0, DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(t.year, t.month, t.day)).inDays);
      final mood = moodOf(e);
      if (ago < 7) {
        weekDays.add(ago);
        words += '${e.title} ${plainText(e.body)}'.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
        weekMoods.addAll(feelingsOf(mood));
        for (final w in _topics(e)) {
          weekTopics[w] = (weekTopics[w] ?? 0) + 1;
        }
      }
      if (ago < 30) {
        days[29 - ago].add(e);
        if (mood != null) month[29 - ago] ??= mood;
        hours[t.hour]++;
      } else {
        older = true;
      }
      if (ago < 28 && mood != null) {
        final half = ago < 14 ? now2 : before2;
        half.$1.add(mood);
        if (_hard(e)) half.$2.add(mood);
      }
      if (ago < 90 && mood != null) {
        for (final w in _topics(e)) {
          (topics[w] ??= []).add(e);
        }
        moodDays++;
        if (_hard(e)) heavyDays++;
      }
      if (ago < 90) {
        if (mood != null) season[ago] ??= isHeavy(mood);
        if (_sounds(e)) season[ago] = true;
      }
      if (written.add(DateTime(t.year, t.month, t.day))) weekdays[t.weekday - 1]++;
      if (mood != null) {
        moods[partOf(t)]++;
        if (_hard(e)) heavy[partOf(t)]++;
      }
    }
    total = all.length;
  }

  final DateTime now;

  /// Every entry with its local time, newest first.
  late final List<(EntrySummary, DateTime)> local;

  int total = 0, words = 0;

  /// Whether anything is older than the month, so a longer look back has something to show.
  bool older = false;
  // how many days ago each written day of the week was
  final weekDays = <int>{};
  // the newest mood of each of the last 30 days, oldest first, null where none was recorded
  final month = List<String?>.filled(30, null);

  /// The entries of each of those days.
  final days = List.generate(30, (_) => <EntrySummary>[]);
  final weekMoods = <String>[];
  final weekTopics = <String, int>{};
  final written = <DateTime>{};
  // how many written days fall on each weekday
  final weekdays = List.filled(7, 0);
  final moods = List.filled(4, 0), heavy = List.filled(4, 0);

  final hours = List.filled(24, 0);
  // every mood and the heavy ones, for the last two weeks and the two before
  final now2 = (<String>[], <String>[]), before2 = (<String>[], <String>[]);
  // the entries of the last 90 days that hold a word
  final topics = <String, List<EntrySummary>>{};
  // whether each of the last 90 days was heavy by its newest mood or held crisis words, today first
  final season = List<bool?>.filled(90, null);
  int moodDays = 0, heavyDays = 0;

  /// Whether the week was hard enough that the page should keep its jokes to itself.
  bool get hardWeek {
    final known = season.take(7).nonNulls;
    return known.isNotEmpty && known.where((h) => h).length * 2 >= known.length || _crisisIn(7);
  }

  /// Whether an entry of the last [lately] days sounds like a crisis, whatever its mood says.
  /// Nothing on the page may then call that time light.
  bool _crisisIn(int lately) => days.sublist(30 - lately).expand((d) => d).any(_sounds);

  /// The last week told in a few sentences.
  List<String> get weekStory {
    if (weekDays.isEmpty) return ['A quiet week. Your journal is here when you want it.'];
    final n = weekDays.length;
    final counts = <String, int>{};
    for (final f in weekMoods) {
      counts[f] = (counts[f] ?? 0) + 1;
    }
    final felt = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    // the days with a mood, oldest first, and which of them were heavy
    final heavy = [for (var i = 23; i < 30; i++) if (season[29 - i] case final h?) (i, h)];
    final last = heavy.where((d) => d.$2).lastOrNull;
    final minds = weekTopics.keys.where((w) => weekTopics[w]! > 1).toList()..sort((a, b) => weekTopics[b]!.compareTo(weekTopics[a]!));
    return [
      'You journaled on ${n == 7 ? 'every one' : '$n'} of the last 7 days.',
      if (words > 0) 'That came to $words ${words == 1 ? 'word' : 'words'}.',
      if (felt.length > 1 && counts[felt[0]]! > counts[felt[1]]!)
        '${capital(felt.first)} came up most.'
      else if (felt.isNotEmpty)
        'You felt ${felt.length > 3 ? 'many things, among them ' : ''}${moodName(felt.take(3).join(', '))}.',
      if (heavy.length > 2 && !weekMoods.any(isHeavy) && !_crisisIn(7))
        'None of the days you logged felt heavy.'
      else if (heavy.length > 2 && heavy.every((d) => d.$2))
        'It has been a heavy week. Go gently.'
      else if (last != null && last != heavy.last && !_crisisIn(7))
        '${DateFormat.EEEE().format(dayAt(last.$1))} was heavy, and a lighter day came after it.',
      if (minds.isNotEmpty) 'On your mind: ${minds.take(3).join(', ')}.',
    ];
  }

  /// The date of a place in [month].
  DateTime dayAt(int i) => DateTime(now.year, now.month, now.day - 29 + i);

  /// The entries behind each feeling, the most frequent first.
  List<MapEntry<String, List<EntrySummary>>> feelings(Span span) {
    final felt = <String, List<EntrySummary>>{};
    for (final e in span == Span.month ? days.reversed.expand((d) => d) : months(span).reversed.expand((m) => m.$2)) {
      for (final f in feelingsOf(moodOf(e))) {
        (felt[f] ??= []).add(e);
      }
    }
    return felt.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
  }

  /// The first day and the entries of each month, oldest first.
  List<(DateTime, List<EntrySummary>)> months(Span span) => [
    for (var back = span == Span.year ? 11 : 5; back >= 0; back--)
      if (DateTime(now.year, now.month - back) case final m)
        (m, [for (final (e, t) in local) if (t.year == m.year && t.month == m.month) e]),
  ];

  String? feltTakeaway(Span span) {
    final top = feelings(span);
    final count = top.fold(0, (n, e) => n + e.value.length);
    if (count < 3) return null;
    if (top.length == 1) return 'Every mood you logged was ${top.first.key}.';
    if (top[0].value.length == top[1].value.length) return '${top.length} different feelings in the ${span.title.toLowerCase()}.';
    return '${capital(top.first.key)} came up most, out of ${top.length} different feelings.';
  }

  /// Names the heaviest and lightest month when they are clearly apart, and otherwise counts the heavy moods.
  String? monthsTakeaway(Span span) {
    final found = [
      for (final (m, entries) in months(span))
        if (entries.where((e) => moodOf(e) != null).toList() case final l when l.isNotEmpty) (m, l.where(_hard).length, l.length, entries.any(_sounds)),
    ];
    final all = found.fold(0, (n, m) => n + m.$3), hard = found.fold(0, (n, m) => n + m.$2);
    if (all < 3) return null;
    final known = found.where((m) => m.$3 >= 5).toList()..sort((a, b) => (b.$2 / b.$3).compareTo(a.$2 / a.$3));
    if (known.length > 1 && _apart((known.first.$2, known.first.$3), (known.last.$2, known.last.$3))) {
      // named only when no other month ties or goes further, the ones with few moods included
      double share((DateTime, int, int, bool) m) => m.$2 / m.$3;
      final top = known.first, low = known.last;
      final heaviest = found.every((m) => m == top || share(m) < share(top)) ? DateFormat.MMMM().format(top.$1) : null;
      final lightest = !low.$4 && found.every((m) => m == low || share(m) > share(low)) ? DateFormat.MMMM().format(low.$1) : null;
      if (heaviest != null) return '$heaviest was the heaviest month${lightest == null ? '' : ', and $lightest the lightest'}.';
      if (lightest != null) return '$lightest was the lightest month.';
    }
    return hard == 0 ? 'None of the $all moods you logged were heavy.' : '$hard of the $all moods you logged ${hard == 1 ? 'was' : 'were'} heavy.';
  }

  /// What moved between the last two weeks and the two before, or null when nothing clearly did.
  String? get changed {
    final (a, b) = (now2, before2);
    if (a.$1.length < 4 || b.$1.length < 4) return null;
    final shift = a.$2.length / a.$1.length - b.$2.length / b.$1.length;
    final clear = _apart((a.$2.length, a.$1.length), (b.$2.length, b.$1.length));
    if (clear && shift < 0) return _crisisIn(14) ? null : 'The last two weeks felt lighter than the two before.';
    if (clear) return 'The last two weeks felt heavier than the two before. Go gently.';
    final counts = <String, int>{};
    for (final f in a.$1.expand(feelingsOf)) {
      counts[f] = (counts[f] ?? 0) + 1;
    }
    final before = b.$1.expand(feelingsOf).toSet();
    final fresh = [for (final e in counts.entries) if (e.value >= 2 && !before.contains(e.key)) e.key];
    return fresh.isEmpty ? null : '${capital(fresh.first)} showed up in the last two weeks, and not in the two before.';
  }

  /// Words that turn up clearly more on heavier days, or on lighter ones, with their entries.
  List<MapEntry<String, List<EntrySummary>>> wordsWith({required bool heavier}) {
    if (moodDays < 8) return const [];
    // most entries with the word lean this way, and clearly more of them than of the entries without it
    bool leans(List<EntrySummary> l) {
      final hard = l.where((e) => isHeavy(moodOf(e))).length, n = l.length;
      final share = hard / n, usual = heavyDays / moodDays;
      return n >= 3 &&
          n < moodDays &&
          (heavier ? share > .5 && share > usual : share < .5 && share < usual) &&
          _apart((hard, n), (heavyDays - hard, moodDays - n));
    }

    return topics.entries.where((w) => leans(w.value)).toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
  }

  /// The latest heavy days that were written after, newest first, and whether a lighter one came within three days.
  /// Null when there are few of them, or when that was not usual.
  List<bool>? get eased {
    final found = <bool>[];
    for (var ago = 1; ago < season.length && found.length < 12; ago++) {
      final next = season.sublist(max(0, ago - 3), ago).nonNulls;
      if (season[ago] == true && next.isNotEmpty) found.add(next.contains(false));
    }
    return found.length >= 4 && found.where((e) => e).length * 2 > found.length ? found : null;
  }

  /// A lighter day from at least two weeks ago to read again: this date in an earlier year, or another one each day.
  late final (EntrySummary, String)? revisit = () {
    final old = [
      for (final (e, t) in local)
        if (t.isBefore(DateTime(now.year, now.month, now.day - 13)))
          if (moodOf(e) case final m? when !isHeavy(m)) (e, t),
    ];
    if (old.isEmpty) return null;
    // the text is read last and only until one fits, as a long journal would take a while
    bool fits((EntrySummary, DateTime) f) => plainText(f.$1.body).length >= 40 && !_sounds(f.$1);
    final date = DateTime.utc(now.year, now.month, now.day);
    final turn = date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay % old.length;
    final pick =
        old.where((f) => f.$2.month == now.month && f.$2.day == now.day).where(fits).firstOrNull ??
        old.skip(turn).followedBy(old.take(turn)).where(fits).firstOrNull;
    if (pick == null) return null;
    final (e, t) = pick;
    final years = now.year - t.year;
    if (t.month == now.month && t.day == now.day) return (e, years == 1 ? 'A year ago today' : '$years years ago today');
    final ago = date.difference(DateTime.utc(t.year, t.month, t.day)).inDays;
    return (e, ago < 60 ? '${ago ~/ 7} weeks ago' : ago < 365 ? '${ago ~/ 30} months ago' : ago < 730 ? 'Over a year ago' : 'Over ${ago ~/ 365} years ago');
  }();

  /// Closer words for a broad feeling that keeps coming up.
  String? closerWords(Span span) {
    for (final MapEntry(key: f, value: found) in feelings(span).take(6)) {
      if (_closer[f] case final words? when found.length >= 3) {
        return '${capital(f)} came up ${found.length} times. Was it ever closer to $words? An exact word can make a feeling easier to handle.';
      }
    }
    return null;
  }

  /// The hour most entries of the month start in, once a habit shows.
  int? get usualHour {
    final count = hours.reduce((a, b) => a + b);
    var top = 0;
    for (var h = 1; h < 24; h++) {
      if (hours[h] > hours[top]) top = h;
    }
    return count >= 6 && hours[top] * 5 >= count * 2 ? top : null;
  }

  bool get enough => total >= 3;

  String? get monthTakeaway {
    final known = month.whereType<String>().toList();
    if (known.length < 3) return null;
    final h = known.where(isHeavy).length;
    if (h * 2 > known.length) return 'More heavy days than light ones this month. Writing them down is already a way of looking after yourself.';
    if (h * 2 == known.length) return 'As many heavy days as light ones this month.';
    if (_crisisIn(30)) return null;
    if (h == 0) return days.expand((d) => d).any((e) => isHeavy(moodOf(e))) ? 'Mostly lighter days this month.' : 'No heavy days recorded this month.';
    return 'Mostly lighter days this month, with $h heavier ${h == 1 ? 'one' : 'ones'}.';
  }

  /// Names the part of the day whose entries are clearly lighter, once each part has a few moods.
  String? get partTakeaway {
    final shares = [for (var i = 0; i < 4; i++) if (moods[i] >= 3) (i, heavy[i] / moods[i])];
    if (shares.length < 2) return null;
    shares.sort((a, b) => b.$2.compareTo(a.$2));
    final (a, b) = (shares.first.$1, shares.last.$1);
    if (!_apart((heavy[a], moods[a]), (heavy[b], moods[b]))) return null;
    return '${parts[b]} entries tend to be lighter than ${parts[a].toLowerCase()} ones.';
  }

  /// Names the weekdays written on clearly more than an even spread would give, after two weeks of days.
  String? get weekdayTakeaway {
    if (written.length < 14) return null;
    final even = written.length / 7;
    final least = even + max(even * .25, 2.5 * sqrt(written.length * 6) / 7);
    final top = [
      for (var i = 0; i < 7; i++)
        // 1 January 2024 was a Monday
        if (weekdays[i] >= least) '${DateFormat('EEEE').format(DateTime(2024, 1, 1 + i))}s',
    ];
    return top.isEmpty ? null : 'You write most on ${moodName(top.join(', '))}.';
  }
}
