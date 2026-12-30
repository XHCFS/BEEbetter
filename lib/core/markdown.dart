import 'package:markdown/markdown.dart' as md;

import 'emotions.dart';

/// Feeling words a writer can tag inline as `:anxious:` or with an intensity, `:anxious 7:`.
final feelingWords = [for (final e in emotions) e.word];

final feelingPattern = RegExp(':(${feelingWords.join('|')})(?: (10|[1-9]))?:');

/// Journaling cards written as `> [!gratitude]` and so on, with their labels.
const callouts = {
  'gratitude': 'Grateful for',
  'win': 'A win',
  'worry': 'A worry',
  'reframe': 'Another way to see it',
  'intention': 'Intention',
};

/// Every inline feeling in [text], in order, with its intensity from 1 to 10 when given.
List<(String, int?)> feelingsIn(String text) => [
  for (final m in feelingPattern.allMatches(text))
    (m[1]!, m[2] == null ? null : int.parse(m[2]!)),
];

/// The feeling the writer marked strongest, the last one on a tie, or null when none is tagged.
String? strongestFeeling(String text) {
  (String, int)? best;
  for (final (word, level) in feelingsIn(text)) {
    final l = level ?? 5;
    if (best == null || l >= best.$2) best = (word, l);
  }
  return best?.$1;
}

/// The words of a Markdown entry without its syntax, for previews, search and the mood model.
// working it out is slow, and lists ask for the same entries again on every change, so the answers are kept
// shortcut: about 4 million letters are kept, a longer journal works the rest out again each time
String plainText(String source) {
  if (_plain[source] case final known?) return known;
  final plain = _plain[source] = _plainText(source);
  _kept += source.length;
  while (_kept > 4000000) {
    final oldest = _plain.keys.first;
    _plain.remove(oldest);
    _kept -= oldest.length;
  }
  return plain;
}

final _plain = <String, String>{};
int _kept = 0;

/// Remembers that [source] reads as [plain], for words that were gone through in the background.
void keepPlain(String source, String plain) {
  if (_plain[source] != null) return;
  _plain[source] = plain;
  _kept += source.length;
}

String _plainText(String source) {
  final prepared = source
      .replaceAllMapped(feelingPattern, (m) => m[1]!)
      .replaceAllMapped(RegExp(r'\[\[([^\]\n]+)\]\]'), (m) => m[1]!)
      .replaceAll(RegExp(r'^> \[!\w+\]\s*$', multiLine: true), '>');
  final html = md.markdownToHtml(
    prepared,
    extensionSet: md.ExtensionSet.gitHubFlavored,
  );
  return html
      .replaceAll(RegExp(r'<(br|/p|/li|/h\d|/tr|/blockquote)[^>]*>'), '\n')
      .replaceAll(RegExp(r'<[^>]+>'), '')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .replaceAll(RegExp(r'\n{2,}'), '\n')
      .trim();
}
