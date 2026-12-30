import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import '../../design/waiting.dart';
import '../../ai/speech.dart';

/// Pick, download and remove the on-device transcription model, and the spoken language.
class SpeechPage extends StatefulWidget {
  const SpeechPage({super.key, required this.speech});
  final Speech speech;
  @override
  State<SpeechPage> createState() => _SpeechPageState();
}

class _SpeechPageState extends State<SpeechPage> {
  ({WhisperModel? model, String lang})? settings;
  final installed = <WhisperModel>{};
  WhisperModel? loading;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    final s = await widget.speech.settings();
    final have = {for (final (m, _, _) in Speech.models) if (await widget.speech.installed(m)) m};
    if (mounted) {
      setState(() {
        settings = s;
        installed
          ..clear()
          ..addAll(have);
      });
    }
  }

  Future<void> download(WhisperModel m) async {
    setState(() => loading = m);
    try {
      await widget.speech.download(m);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The download didn’t finish. Check the connection and try again.')),
        );
      }
    }
    if (mounted) setState(() => loading = null);
    await refresh();
  }

  String size(WhisperModel m) => '${(m.sizeBytes / 1e6).round()} MB';

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final s = settings;
    Widget header(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
      child: Text(t.toUpperCase(), style: type.labelSmall?.copyWith(letterSpacing: 0.4)),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Transcription')),
      body: s == null
          ? const SizedBox.shrink()
          : FadeIn(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                children: [
                  header('Model'),
                  Card(
                    child: Column(
                      children: [
                        for (final (m, name, detail) in Speech.models)
                          ListTile(
                            title: Text(name),
                            subtitle: Text('$detail · ${size(m)}'),
                            onTap: installed.contains(m) ? () => widget.speech.choose(m, s.lang).then((_) => refresh()) : null,
                            trailing: loading == m
                                ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                                : !installed.contains(m)
                                    ? TextButton(onPressed: loading == null ? () => download(m) : null, child: const Text('Download'))
                                    : Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          if (s.model == m) const Icon(CupertinoIcons.checkmark_alt),
                                          IconButton(
                                            tooltip: 'Remove $name model',
                                            onPressed: () => widget.speech.remove(m).then((_) => refresh()),
                                            icon: const Icon(CupertinoIcons.trash, size: 20),
                                          ),
                                        ],
                                      ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      'Models come from the open whisper.cpp project and are checked before use. '
                      'Recordings and their words stay on this device.',
                      style: type.bodySmall,
                    ),
                  ),
                  header('Spoken language'),
                  Card(
                    child: Column(
                      children: [
                        for (final MapEntry(key: code, value: name) in Speech.languages.entries)
                          ListTile(
                            title: Text(name),
                            trailing: s.lang == code ? const Icon(CupertinoIcons.checkmark_alt) : null,
                            onTap: () => widget.speech.choose(s.model, code).then((_) => refresh()),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
