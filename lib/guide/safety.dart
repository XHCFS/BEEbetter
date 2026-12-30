import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

// shortcut: English phrases only, matched on the device; add other languages with native speakers' wording
// lookaheads skip idioms like "die of embarrassment" and "kill myself laughing"
final _crisis = RegExp(
  r"\b(kill(ing)? myself(?! (laughing|with laughter))|suicid(e|al)|end(ing)? (my life|it all)|take my (own )?life|want(ed)? to die(?! (of|from) (embarrassment|laughter|laughing|boredom|cringe)| laughing)|wish i (was|were) dead|"
  r"better off (dead|without me)|no reason to (live|go on)|self[- ]?harm|hurt(ing)? myself|cut(ting)? myself|"
  r"don'?t want to (be alive|live|wake up))\b",
  caseSensitive: false,
);

/// Whether [text] contains words that often come with thoughts of suicide or self-harm.
/// Bold marks, line breaks and curly apostrophes inside a phrase do not hide it.
bool soundsLikeCrisis(String text) =>
    _crisis.hasMatch(text.replaceAll('’', "'").replaceAll(RegExp(r'[*_~`]+'), '').replaceAll(RegExp(r'\s+'), ' '));

const _lines = [
  ('Anywhere', 'Emergency services', 'Call your local emergency number if you might act on these thoughts.', null),
  ('United States', '988 Suicide & Crisis Lifeline', 'Call or text 988, any time.', 'tel:988'),
  ('UK and Ireland', 'Samaritans', 'Call 116 123, free, any time.', 'tel:116123'),
  ('Every country', 'Find A Helpline', 'Free, confidential lines near you.', 'https://findahelpline.com'),
];

/// A calm sheet with help lines. Opening one is the only thing that leaves the app.
Future<void> showSupport(BuildContext context, {bool afterEntry = false}) {
  final type = Theme.of(context).textTheme;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(afterEntry ? 'It sounds like a lot right now' : 'Get support now', style: type.titleLarge),
            const SizedBox(height: 8),
            Text(
              afterEntry
                  ? 'Thank you for writing it down. You don’t have to carry this alone. '
                      'Talking to someone can help, tonight or whenever you’re ready.'
                  : 'If you’re struggling or thinking about ending your life, you deserve support right now.',
              style: type.bodyLarge,
            ),
            const SizedBox(height: 16),
            Card(
              child: Column(
                children: [
                  for (final (where, name, detail, link) in _lines)
                    ListTile(
                      leading: Icon(link == null ? CupertinoIcons.exclamationmark_shield : link.startsWith('tel:') ? CupertinoIcons.phone_fill : CupertinoIcons.globe),
                      title: Text(name),
                      subtitle: Text('$where · $detail'),
                      onTap: link == null ? null : () => launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text('BEEbetter is a journal, not a crisis service.', style: type.bodySmall),
          ],
        ),
      ),
    ),
  );
}
