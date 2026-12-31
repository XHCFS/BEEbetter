import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/ports.dart';
import '../../app/prefs.dart';
import '../../core/backup.dart';
import '../../core/files.dart' show slug;
import '../../design/bee.dart';
import '../../design/press.dart';

/// Backups to a file, a plain export, and saving to a server of one's own.
/// It opens above the journals, as picking a file leaves the app and a locked journal closes its pages then.
/// Without a [journal] there is nothing to save yet, so it only offers to bring a backup in.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key, required this.backups, this.journal});
  final Backups backups;
  final JournalId? journal;

  static Future<void> open(BuildContext context, Backups backups, [JournalId? journal]) =>
      Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute<void>(builder: (_) => BackupPage(backups: backups, journal: journal)));

  @override
  ConsumerState<BackupPage> createState() => _BackupState();
}

class _BackupState extends ConsumerState<BackupPage> {
  Backups get backups => widget.backups;
  OwnServer? server;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    OwnServer? now;
    try {
      now = await backups.server();
    } catch (_) {
      // shown as none in use
    }
    if (mounted) {
      setState(() {
        server = now;
        ready = true;
      });
    }
  }

  void say(String text) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Runs [job] behind a progress dialog and says what went wrong. Returns null when it failed or was stopped.
  Future<T?> work<T>(String title, Future<T> Function() job) async {
    final navigator = Navigator.of(context);
    final dialog = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder(valueListenable: backups.progress, builder: (_, done, _) => LinearProgressIndicator(value: done)),
              const SizedBox(height: 16),
              const Text('Keep BEEbetter open until this is done.'),
            ],
          ),
          actions: [TextButton(onPressed: backups.stop, child: const Text('Stop'))],
        ),
      ),
    );
    navigator.push(dialog).ignore();
    try {
      return await job();
    } on BackupError catch (e) {
      if (e.code == 'password') rethrow;
      if (e.code != 'stopped') say(reason(e.code));
    } catch (_) {
      say(reason('failed'));
    } finally {
      if (dialog.isActive) navigator.removeRoute(dialog);
    }
    return null;
  }

  // a locked journal leaves the app only after its owner agreed
  Future<bool> allowed(Iterable<JournalInfo> journals) async =>
      !journals.any((j) => j.settings.locked) || await ref.read(portsProvider).authenticate();

  List<JournalInfo> get journals => ref.read(journalsProvider).value ?? const [];
  String get day => DateFormat('yyyy-MM-dd').format(DateTime.now());

  Future<void> save() async {
    if (!await allowed(journals) || !mounted) return;
    final password = await showDialog<String>(context: context, builder: (_) => const _Password(fresh: true));
    if (password == null || !mounted) return;
    if (await work('Backing up', () => backups.save('beebetter-$day.beebackup', password: password)) != true) return;
    await ref.read(prefsProvider).write('backup', DateTime.now().toIso8601String());
    if (mounted) setState(() {});
    say('Backup saved and checked.');
  }

  Future<void> restore() async {
    final bool? sealed;
    try {
      sealed = await backups.pick();
    } on BackupError catch (e) {
      return say(reason(e.code));
    }
    if (sealed == null) return;
    String? password;
    var wrong = false;
    while (true) {
      if (!mounted) return;
      if (sealed) {
        password = await showDialog<String>(context: context, builder: (_) => _Password(wrong: wrong));
        if (password == null || !mounted) return;
      }
      try {
        final r = await work('Restoring', () => backups.restore(password));
        return r == null ? null : done(r);
      } on BackupError {
        wrong = true;
      }
    }
  }

  void done(Restored r) {
    final first = widget.journal == null;
    say([
      switch (r.added) {
        0 => r.here > 0 ? 'Everything in this backup is already here.' : 'There were no entries in this backup.',
        1 => '1 entry added.',
        final n => '$n entries added.',
      },
      if (!r.whole) 'Part of the backup is damaged. Everything that could be read is back.',
    ].join(' '));
    // the journal behind this page is what they came for
    if (first && mounted) Navigator.pop(context);
  }

  Future<void> export(JournalInfo j) async {
    if (!await allowed([j]) || !mounted) return;
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Export ${j.settings.name}?'),
        content: const Text('Entries and voice notes are saved as plain files in a zip. Anyone who gets the file can read it.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Export')),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    final name = slug(j.settings.name);
    if (await work('Exporting', () => backups.save('${name.isEmpty ? 'journal' : name}-$day.zip', journals: [j.id])) == true) {
      say('Journal exported.');
    }
  }

  Future<void> connect() async {
    if (!await allowed(journals) || !mounted) return;
    final restored = await Navigator.push<Restored?>(
      context,
      MaterialPageRoute(builder: (_) => _ServerPage(backups: backups, work: work, empty: widget.journal == null)),
    );
    await refresh();
    if (restored != null) done(restored);
  }

  Future<void> send() async {
    if (!await allowed(journals) || !mounted) return;
    final sent = await attempt('Saving to your server', () async {
      await backups.send();
      return true;
    });
    await refresh();
    if (sent == true) say('Your server is up to date.');
  }

  Future<void> fetch() async {
    final r = await attempt('Restoring', backups.fetch);
    await refresh();
    if (r != null) done(r);
  }

  // the password here is the one the server was set up with, so there is nobody to ask for another
  Future<T?> attempt<T>(String title, Future<T> Function() job) async {
    try {
      return await work(title, job);
    } on BackupError catch (e) {
      say(reason(e.code == 'password' ? 'seal' : e.code));
      return null;
    }
  }

  Future<void> forget() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Stop using this server?'),
        content: const Text('What is on the server stays there. New entries are kept on this phone only.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Stop using it')),
        ],
      ),
    );
    if (sure != true) return;
    await backups.forget().catchError((_) {});
    await refresh();
  }

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    final first = widget.journal == null;
    final journal = (ref.watch(journalsProvider).value ?? const []).where((j) => j.id == widget.journal).firstOrNull;
    final last = DateTime.tryParse(ref.read(prefsProvider).read('backup') ?? '');
    Widget header(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
      child: Text(t.toUpperCase(), style: type.labelSmall?.copyWith(letterSpacing: 0.4)),
    );
    Widget row(IconData icon, String title, String detail, VoidCallback open) =>
        ListTile(leading: Icon(icon), title: Text(title), subtitle: Text(detail), onTap: open);
    final s = server;
    return Scaffold(
      appBar: AppBar(title: Text(first ? 'Restore a backup' : 'Backup and restore')),
      body: SafeArea(
        bottom: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
              children: [
                const Center(child: Bee('jar', size: 150)),
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    first
                        ? 'Bring your journals back from a backup file or from your own server.'
                        : s == null
                        ? 'Your journals are only on this phone. If it breaks or gets lost they are gone, so keep a copy somewhere else.'
                        : 'Your journals are on this phone, with a copy on your server.',
                    textAlign: TextAlign.center,
                    style: type.bodyMedium,
                  ),
                ),
                header('File'),
                Card(
                  child: Column(
                    children: [
                      if (!first) ...[
                        row(
                          CupertinoIcons.tray_arrow_down,
                          'Back up now',
                          last == null
                              ? 'All journals in one file, locked with a password.'
                              : 'Last backup ${DateFormat.yMMMMd().format(last)}',
                          save,
                        ),
                        const Divider(indent: 56),
                      ],
                      row(
                        CupertinoIcons.arrow_counterclockwise,
                        first ? 'Choose a backup file' : 'Restore a backup',
                        first ? 'A .beebackup file or an exported zip.' : 'Adds what is missing. Nothing here is changed.',
                        restore,
                      ),
                      if (journal != null) ...[
                        const Divider(indent: 56),
                        row(
                          CupertinoIcons.square_arrow_up,
                          'Export ${journal.settings.name}',
                          'Plain files in a zip that any computer can read.',
                          () => export(journal),
                        ),
                      ],
                    ],
                  ),
                ),
                if (ready) ...[
                  header('Your own server'),
                  Card(
                    child: Column(
                      children: s == null
                          ? [
                              row(
                                CupertinoIcons.cloud,
                                first ? 'Restore from your server' : 'Save to your own server',
                                'A VPS or home server with WebDAV.',
                                connect,
                              ),
                            ]
                          : [
                              ListTile(
                                leading: Icon(
                                  s.error == null ? CupertinoIcons.cloud : CupertinoIcons.exclamationmark_triangle,
                                  color: s.error == null ? null : Theme.of(context).colorScheme.error,
                                ),
                                title: Text(Uri.tryParse(s.address)?.host ?? s.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Text([
                                  if (s.error case final e?) reason(e == 'password' ? 'seal' : e),
                                  if (s.saved case final t?) 'Last saved ${DateFormat.MMMMd().add_jm().format(t)}.' else 'Nothing saved yet.',
                                ].join(' ')),
                                onTap: s.error == null || s.error == 'offline' ? null : connect,
                              ),
                              const Divider(indent: 56),
                              row(CupertinoIcons.arrow_2_circlepath, 'Save now', 'It also saves by itself after you leave the app.', send),
                              const Divider(indent: 56),
                              SwitchListTile.adaptive(
                                secondary: const Icon(CupertinoIcons.wifi),
                                title: const Text('Only on Wi-Fi'),
                                value: s.wifi,
                                onChanged: (on) async {
                                  setState(() => server = (address: s.address, user: s.user, wifi: on, saved: s.saved, error: s.error));
                                  await backups.wifiOnly(on).catchError((_) {});
                                  await refresh();
                                },
                              ),
                              const Divider(indent: 56),
                              row(CupertinoIcons.arrow_counterclockwise, 'Restore from this server', 'Adds what is missing here.', fetch),
                              const Divider(indent: 56),
                              row(CupertinoIcons.xmark, 'Stop using this server', 'What is on it stays there.', forget),
                            ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: Text(
                      'Everything is encrypted on this phone before it is sent. The server only sees files it can’t open.',
                      style: type.bodySmall,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a backup failure means and what to do about it.
String reason(String code) => switch (code) {
  'password' => 'That password doesn’t open this backup.',
  'seal' => 'The backup password doesn’t match what is on the server.',
  'damaged' => 'This isn’t a BEEbetter backup, or it is damaged.',
  'space' => 'There isn’t enough free space on this phone.',
  'empty' => 'There is no backup in that folder yet.',
  'taken' => 'Another phone saves its journals there now.',
  'login' => 'The server didn’t accept the user name or password.',
  'folder' => 'That folder isn’t on the server. Create it there first.',
  'moved' => 'The server sent the app to another address. Check the one you typed.',
  'full' => 'The server is out of space.',
  'server' => 'The server had a problem. Try again later.',
  'unsafe' => 'The connection isn’t secure. The server needs a valid certificate.',
  'offline' => 'Couldn’t reach the server.',
  'forgotten' => 'The saved login can’t be read anymore. Set the server up again.',
  'picker' => 'This phone has no app for picking files.',
  _ => 'That didn’t work. Check the free space and try again.',
};

/// A field for a password that can be looked at.
class _Secret extends StatefulWidget {
  const _Secret({required this.controller, required this.label, this.error, this.onChanged, this.focus = false});
  final TextEditingController controller;
  final String label;
  final String? error;
  final ValueChanged<String>? onChanged;
  final bool focus;
  @override
  State<_Secret> createState() => _SecretState();
}

class _SecretState extends State<_Secret> {
  bool shown = false;
  @override
  Widget build(BuildContext context) => TextField(
    controller: widget.controller,
    onChanged: widget.onChanged,
    autofocus: widget.focus,
    obscureText: !shown,
    enableSuggestions: false,
    autocorrect: false,
    decoration: InputDecoration(
      // a dialog is as white as a field
      fillColor: context.findAncestorWidgetOfExactType<AlertDialog>() == null ? null : Theme.of(context).colorScheme.surface,
      labelText: widget.label,
      errorText: widget.error,
      errorMaxLines: 3,
      suffixIcon: IconButton(
        tooltip: shown ? 'Hide password' : 'Show password',
        icon: Icon(shown ? CupertinoIcons.eye_slash : CupertinoIcons.eye, size: 20),
        onPressed: () => setState(() => shown = !shown),
      ),
    ),
  );
}

const _shortest = 8;

/// Asks for the password of a backup, twice when it is a [fresh] one.
class _Password extends StatefulWidget {
  const _Password({this.fresh = false, this.wrong = false});
  final bool fresh, wrong;
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final one = TextEditingController(), two = TextEditingController();
  late bool wrong = widget.wrong;

  @override
  void dispose() {
    one.dispose();
    two.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final good = widget.fresh ? one.text.length >= _shortest && one.text == two.text : one.text.isNotEmpty;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.fresh ? 'Choose a password' : 'Backup password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.fresh
                ? 'You need it to restore this backup. Write it down, because nobody can reset it.'
                : 'Type the password you chose for this backup.',
          ),
          const SizedBox(height: 16),
          _Secret(
            controller: one,
            focus: true,
            label: widget.fresh ? 'At least $_shortest characters' : 'Password',
            error: wrong ? reason('password') : null,
            onChanged: (_) => setState(() => wrong = false),
          ),
          if (widget.fresh) ...[
            const SizedBox(height: 12),
            _Secret(
              controller: two,
              label: 'Again',
              error: two.text.isNotEmpty && !one.text.startsWith(two.text) ? 'These don’t match.' : null,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(onPressed: good ? () => Navigator.pop(context, one.text) : null, child: Text(widget.fresh ? 'Back up' : 'Open')),
      ],
    );
  }
}

/// The address and passwords of a server. Pops with what was restored when journals came from it.
class _ServerPage extends StatefulWidget {
  const _ServerPage({required this.backups, required this.work, required this.empty});
  final Backups backups;
  final Future<T?> Function<T>(String title, Future<T> Function() job) work;

  /// There are no journals here yet, so the server must hold some.
  final bool empty;
  @override
  State<_ServerPage> createState() => _ServerState();
}

class _ServerState extends State<_ServerPage> {
  final address = TextEditingController(text: 'https://'), user = TextEditingController(), pass = TextEditingController();
  final seal = TextEditingController(), again = TextEditingController();
  bool wifi = true;
  String? error;

  @override
  void dispose() {
    for (final c in [address, user, pass, seal, again]) {
      c.dispose();
    }
    super.dispose();
  }

  Uri? get place {
    final u = Uri.tryParse(address.text.trim());
    return u != null && u.scheme == 'https' && u.host.isNotEmpty && u.userInfo.isEmpty && !u.hasQuery && !u.hasFragment ? u : null;
  }

  bool get good => place != null && (widget.empty ? seal.text.isNotEmpty : seal.text.length >= _shortest && seal.text == again.text);

  Future<void> submit() async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => error = null);
    final b = widget.backups;
    final login = (address: '$place', user: user.text, pass: pass.text, seal: seal.text, wifi: wifi);
    try {
      Restored? restored;
      final free = widget.empty ? false : await widget.work('Connecting', () => b.connect(login));
      if (free == null || !mounted) return;
      if (!free) {
        if (!widget.empty &&
                !await sure(
                  'This folder has journals from another phone',
                  'They are added to the ones here, and this phone saves there from now on. The other phone stops saving to it.',
                  'Bring them here',
                ) ||
            !mounted) {
          return;
        }
        restored = await widget.work('Restoring', () => b.fetch(login));
        if (restored == null) return;
        // once the folder is taken over nothing knows of the rest anymore
        if (!restored.whole &&
                !await sure(
                  'Part of what is there can’t be read',
                  'Everything else is on this phone now. If this phone saves to that folder from now on, the damaged part can’t be brought back later.',
                  'Save there anyway',
                ) ||
            await widget.work('Connecting', () => b.connect(login, claim: true)) == null) {
          if (mounted) Navigator.pop(context, restored);
          return;
        }
      }
      await widget.work('Saving to your server', () => b.send(claim: !free));
      if (mounted) Navigator.pop(context, restored);
    } on BackupError {
      if (mounted) setState(() => error = reason('seal'));
    }
  }

  Future<bool> sure(String title, String text, String yes) async =>
      mounted &&
      await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(title),
              content: Text(text),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
                TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(yes)),
              ],
            ),
          ) ==
          true;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    void changed([String? _]) => setState(() => error = null);
    Widget field(TextEditingController c, String label, {TextInputType? keyboard, String? error}) => TextField(
      controller: c,
      keyboardType: keyboard,
      autocorrect: false,
      enableSuggestions: false,
      onChanged: changed,
      decoration: InputDecoration(labelText: label, errorText: error),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Your own server')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                Text(
                  widget.empty
                      ? 'Type the address of the folder your other phone saves to.'
                      : 'Any server that speaks WebDAV over https works, like Nextcloud or rclone on a VPS. Make a folder for BEEbetter there first.',
                  style: type.bodyMedium,
                ),
                const SizedBox(height: 20),
                field(address, 'Folder address', keyboard: TextInputType.url,
                    error: address.text.startsWith('http:') ? 'It has to start with https://' : null),
                const SizedBox(height: 12),
                field(user, 'User name'),
                const SizedBox(height: 12),
                _Secret(controller: pass, label: 'Server password', onChanged: changed),
                const SizedBox(height: 28),
                Text('Backup password', style: type.titleMedium),
                const SizedBox(height: 4),
                Text(
                  widget.empty
                      ? 'The one you chose when you set this server up on your other phone.'
                      : 'Your journals are encrypted with it before they leave this phone. Write it down, because nobody can reset it.',
                  style: type.bodyMedium,
                ),
                const SizedBox(height: 12),
                _Secret(controller: seal, label: widget.empty ? 'Backup password' : 'At least $_shortest characters', error: error, onChanged: changed),
                if (!widget.empty) ...[
                  const SizedBox(height: 12),
                  _Secret(
                    controller: again,
                    label: 'Again',
                    error: again.text.isNotEmpty && !seal.text.startsWith(again.text) ? 'These don’t match.' : null,
                    onChanged: changed,
                  ),
                ],
                const SizedBox(height: 16),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Only on Wi-Fi'),
                  subtitle: const Text('Voice notes can be large.'),
                  value: wifi,
                  onChanged: (v) => setState(() => wifi = v),
                ),
                const SizedBox(height: 20),
                Press(builder: (_) => FilledButton(onPressed: good ? submit : null, child: Text(widget.empty ? 'Restore' : 'Connect'))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
