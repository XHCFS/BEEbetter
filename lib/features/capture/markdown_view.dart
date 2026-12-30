import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:url_launcher/url_launcher.dart';

import '../../core/markdown.dart';
import '../../design/waiting.dart';
import '../../design/tokens.dart';
import '../honeycomb/comb_index.dart' show moodTint;
import 'voice.dart';

const calloutIcons = {
  'gratitude': CupertinoIcons.heart_fill,
  'win': CupertinoIcons.star_fill,
  'worry': CupertinoIcons.cloud_fill,
  'reframe': CupertinoIcons.arrow_2_circlepath,
  'intention': CupertinoIcons.scope,
};

const calloutHints = {
  'gratitude': 'Something good you noticed',
  'win': 'Something you did, however small',
  'worry': 'Set a worry down where you can see it',
  'reframe': 'A kinder or truer way to look at it',
  'intention': 'What you want to do next',
};

const calloutTints = {
  'gratitude': Color(0xffFF6B81),
  'win': BeeTheme.honey,
  'worry': Color(0xff8E8E93),
  'reframe': Color(0xff34C759),
  'intention': Color(0xff5856D6),
};

/// An entry's Markdown with journaling extras: feelings, cards, links between entries and its own pictures.
class EntryMarkdown extends StatelessWidget {
  const EntryMarkdown({
    super.key,
    required this.text,
    this.folder,
    this.openEntry,
  });
  final String text;

  /// The entry's folder, the only place pictures are read from.
  final Directory? folder;
  final void Function(String title)? openEntry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = theme.textTheme;
    final body = type.bodyLarge?.copyWith(height: 1.6);
    return MarkdownBody(
      data: text,
      selectable: false,
      extensionSet: md.ExtensionSet.gitHubFlavored,
      blockSyntaxes: const [_CalloutSyntax()],
      inlineSyntaxes: [_FeelingSyntax(), _EntryLinkSyntax()],
      builders: {
        'feeling': _FeelingBuilder(),
        'callout': _CalloutBuilder(folder, openEntry),
      },
      // built from the app's own theme: the package's fromTheme only knows Flutter's bundled Material theme
      styleSheet: MarkdownStyleSheet(
        p: body,
        em: const TextStyle(fontStyle: FontStyle.italic),
        strong: const TextStyle(fontWeight: FontWeight.w700),
        del: const TextStyle(decoration: TextDecoration.lineThrough),
        h4: type.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        h5: type.titleSmall,
        h6: type.titleSmall,
        checkbox: body?.copyWith(color: BeeTheme.honeyText),
        blockSpacing: 10,
        listIndent: 22,
        listBullet: body,
        h1: type.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
        h2: type.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        h3: type.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        a: body?.copyWith(
          color: BeeTheme.honeyText,
          fontWeight: FontWeight.w600,
        ),
        blockquote: body?.copyWith(color: type.bodySmall?.color),
        blockquoteDecoration: BoxDecoration(
          border: Border(left: BorderSide(color: theme.dividerColor, width: 3)),
        ),
        blockquotePadding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
        code: type.bodyMedium?.copyWith(
          fontFamily: 'monospace',
          backgroundColor: theme.colorScheme.surfaceContainerHighest,
        ),
        codeblockDecoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        tableBorder: TableBorder.all(color: theme.dividerColor, width: 0.5),
        tableHead: type.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        tableBody: type.bodyMedium,
        tableCellsPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 6,
        ),
        horizontalRuleDecoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: theme.dividerColor, width: 0.5),
          ),
        ),
      ),
      onTapLink: (text, href, title) {
        if (href == null) return;
        if (href.startsWith('entry:')) {
          openEntry?.call(Uri.decodeComponent(href.substring(6)));
        } else if (href.startsWith('https://') || href.startsWith('http://')) {
          launchUrl(Uri.parse(href), mode: LaunchMode.externalApplication);
        }
      },
      imageBuilder: (uri, title, alt) => _picture(context, uri, alt),
    );
  }

  // pictures and voice notes come only from the entry's own folder: nothing is fetched from the network and no path leaves the folder
  Widget _picture(BuildContext context, Uri uri, String? alt) {
    final dir = folder;
    final path = dir == null || uri.hasScheme
        ? null
        : p.normalize(p.join(dir.path, Uri.decodeComponent(uri.path)));
    final audio = uri.path.toLowerCase().endsWith('.wav');
    if (path == null ||
        !p.isWithin(dir!.path, path) ||
        !File(path).existsSync()) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(audio ? CupertinoIcons.waveform : CupertinoIcons.photo, size: 18),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                uri.hasScheme
                    ? 'Online files are not loaded'
                    : audio
                    ? 'Voice note not found'
                    : (alt?.isNotEmpty == true ? alt! : 'Picture not found'),
              ),
            ),
          ],
        ),
      );
    }
    // voice notes use picture syntax, which other Markdown apps also show as an audio player
    if (audio) return VoicePlayer(key: ValueKey(path), file: File(path));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          semanticLabel: alt,
          cacheWidth: 1600,
          gaplessPlayback: true,
          frameBuilder: fadeInPicture,
        ),
      ),
    );
  }
}

class _FeelingSyntax extends md.InlineSyntax {
  _FeelingSyntax() : super(feelingPattern.pattern);
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(
      md.Element.text('feeling', match[1]!)
        ..attributes['level'] = match[2] ?? '',
    );
    return true;
  }
}

class _EntryLinkSyntax extends md.InlineSyntax {
  _EntryLinkSyntax() : super(r'\[\[([^\]\n]+)\]\]');
  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final title = match[1]!.trim();
    parser.addNode(
      md.Element('a', [md.Text(title)])
        ..attributes['href'] = 'entry:${Uri.encodeComponent(title)}',
    );
    return true;
  }
}

/// `> [!gratitude]` and the quoted lines after it become one card.
class _CalloutSyntax extends md.BlockSyntax {
  const _CalloutSyntax();
  @override
  RegExp get pattern => RegExp(
    '^> ?\\[!(${callouts.keys.join('|')})\\]\\s*\$',
    caseSensitive: false,
  );

  @override
  md.Node? parse(md.BlockParser parser) {
    final kind = pattern.firstMatch(parser.current.content)![1]!.toLowerCase();
    parser.advance();
    final lines = <String>[];
    while (!parser.isDone && parser.current.content.startsWith('>')) {
      lines.add(parser.current.content.replaceFirst(RegExp('^> ?'), ''));
      parser.advance();
    }
    return md.Element.empty('callout')
      ..attributes['kind'] = kind
      ..attributes['body'] = lines.join('\n');
  }
}

class _CalloutBuilder extends MarkdownElementBuilder {
  _CalloutBuilder(this.folder, this.openEntry);
  final Directory? folder;
  final void Function(String title)? openEntry;
  @override
  bool isBlockElement() => true;

  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final kind = element.attributes['kind']!;
    final tint = calloutTints[kind]!;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(BeeTheme.radius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(calloutIcons[kind], size: 16, color: tint),
              const SizedBox(width: 6),
              Text(
                callouts[kind]!.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.4),
              ),
            ],
          ),
          const SizedBox(height: 6),
          EntryMarkdown(
            text: element.attributes['body']!,
            folder: folder,
            openEntry: openEntry,
          ),
        ],
      ),
    );
  }
}

class _FeelingBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfterWithContext(
    BuildContext context,
    md.Element element,
    TextStyle? preferredStyle,
    TextStyle? parentStyle,
  ) {
    final word = element.textContent;
    final level = int.tryParse(element.attributes['level'] ?? '');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        color: moodTint(word),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: word),
            if (level != null)
              TextSpan(
                text: '  $level',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
          ],
        ),
        style: (parentStyle ?? preferredStyle)?.copyWith(
          color: BeeTheme.ink,
          fontSize: 14,
          height: 1.4,
        ),
      ),
    );
  }
}
