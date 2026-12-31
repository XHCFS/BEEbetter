import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../app/ports.dart';
import '../guide/guide.dart';
import 'files.dart';

/// What a restore did: entries [added], entries that were [here] already, and how many could not be read.
/// [whole] is false when part of the backup was damaged or missing.
typedef Restored = ({int added, int here, int unreadable, bool whole});

/// A folder on somebody's own server. [seal] is the password everything is encrypted with before it leaves the phone.
typedef Login = ({String address, String user, String pass, String seal, bool wifi});

/// The server in use. [error] is one word for why the last save failed.
typedef OwnServer = ({String address, String user, bool wifi, DateTime? saved, String? error});

/// Why something about a backup failed, in one word from the platform like `password` or `offline`.
class BackupError implements Exception {
  const BackupError(this.code);
  final String code;
}

/// Copies of the journals outside the app: files the person keeps, or a folder on a server of their own.
/// The platform does the packing and sending, so nothing here holds up the screen.
class Backups {
  Backups(this._root, this._journals, this._guide) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'progress') progress.value = call.arguments as double;
    });
  }

  static const _channel = MethodChannel('beebetter/backup');
  final Directory _root;
  final FileJournals _journals;
  final LocalGuide _guide;

  /// How much of the running job is done, from 0 to 1, or null before the first sign of it.
  final progress = ValueNotifier<double?>(null);

  Future<T?> _ask<T>(String method, [Object? arguments]) async {
    progress.value = null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException catch (e) {
      throw BackupError(e.code);
    }
  }

  /// Saves some [journals], or all of them with the prompt packs, to a file the person places.
  /// Returns false when they changed their mind. The file is read back before this says it is done.
  Future<bool> save(String name, {List<JournalId>? journals, String? password}) async =>
      await _ask<bool>('save', {'name': name, 'journals': journals, 'password': password}) ?? false;

  /// Lets the person pick a backup and returns whether it needs a password, or null when they picked none.
  Future<bool?> pick() => _ask<bool>('pick');

  /// Adds what the picked backup holds.
  Future<Restored> restore(String? password) => _bring('unpack', {'password': password});

  Future<void> stop() => _ask('stop');

  Future<OwnServer?> server() async {
    final s = await _ask<Map<Object?, Object?>>('server');
    if (s == null) return null;
    final saved = s['saved'] as int?;
    return (
      address: s['address'] as String,
      user: s['user'] as String,
      wifi: s['wifi'] as bool,
      saved: saved == null ? null : DateTime.fromMillisecondsSinceEpoch(saved),
      error: s['error'] as String?,
    );
  }

  static Map<String, Object?> _args(Login l) =>
      {'address': l.address, 'user': l.user, 'pass': l.pass, 'seal': l.seal, 'wifi': l.wifi};

  /// Starts using a server. Returns false when its folder holds the journals of another phone,
  /// which this one may [claim] after bringing them here.
  Future<bool> connect(Login login, {bool claim = false}) async =>
      await _ask<String>('connect', {..._args(login), 'claim': claim}) == 'ok';

  /// Saves to the server now.
  Future<void> send({bool claim = false}) => _ask('send', {'claim': claim});

  /// Adds what the server holds, from the one in use or from [login].
  Future<Restored> fetch([Login? login]) => _bring('fetch', login == null ? null : _args(login));

  Future<void> wifiOnly(bool on) => _ask('wifi', on);

  /// Stops using the server. What it holds stays there.
  Future<void> forget() => _ask('forget');

  Future<Restored> _bring(String method, Object? arguments) async {
    final got = (await _ask<Map<Object?, Object?>>(method, arguments))!;
    final from = Directory(got['path'] as String);
    try {
      final r = await adopt(from.path, _root.path);
      return (added: r.added, here: r.here, unreadable: r.unreadable, whole: got['whole'] == true && r.unreadable == 0);
    } finally {
      _journals.reload();
      _guide.reload();
      if (await from.exists()) await from.delete(recursive: true);
    }
  }

  /// Deletes what a restore left behind when the app was closed during it.
  static Future<void> clear(Directory root) async {
    final left = Directory(p.join(root.path, 'restore'));
    if (await left.exists()) await left.delete(recursive: true);
  }
}

JournalSettings? _settings(File f) {
  try {
    return settingsFromJson(jsonDecode(f.readAsStringSync()));
  } catch (_) {
    return null;
  }
}

/// Whether [here] still says all that [there] does.
/// Words of a recording and a mood that the app added since are no other version.
bool covers(EntrySummary here, EntrySummary there) {
  final lines = LineSplitter.split(here.body).iterator;
  bool comes(String line) {
    while (lines.moveNext()) {
      if (lines.current == line) return true;
    }
    return false;
  }

  return (there.title.isEmpty || there.title == here.title) &&
      (there.chosenMood == null || there.chosenMood == here.chosenMood) &&
      LineSplitter.split(there.body).where((line) => line.trim().isNotEmpty).every(comes);
}

final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// Adds the entries, journals and prompt packs unpacked at [from] to the app's folder [root].
/// Only what is missing is added: nothing already here is changed, moved or deleted.
/// An entry that says something else in the backup than here is there twice afterwards, as either version may be the wanted one.
Future<({int added, int here, int unreadable})> adopt(String from, String root) => Isolate.run(() async {
  var added = 0, here = 0, unreadable = 0;
  List<Directory> folders(String path) => Directory(path).existsSync()
      ? (Directory(path).listSync(followLinks: false).whereType<Directory>().toList()..sort((a, b) => a.path.compareTo(b.path)))
      : const [];
  Map<EntryId, String> read(String journal) {
    final out = <EntryId, String>{};
    for (final f in Directory(journal).listSync(recursive: true, followLinks: false)) {
      if (f is! File || p.basename(f.path) != 'entry.md') continue;
      try {
        final id = parseEntry(f.readAsStringSync()).id;
        if (!_id.hasMatch(id)) throw const FormatException('id');
        out[id] = f.parent.path;
      } catch (_) {
        unreadable++;
      }
    }
    return out;
  }

  final journals = p.join(root, 'journals');
  // entries by the journal they are in, to find where an export without a journal name belongs
  final home = <EntryId, (JournalId, String)>{};
  for (final d in folders(journals)) {
    for (final MapEntry(key: id, value: folder) in read(d.path).entries) {
      home[id] = (p.basename(d.path), folder);
    }
  }
  EntrySummary entry(String folder) => parseEntry(File(p.join(folder, 'entry.md')).readAsStringSync());
  unreadable = 0;

  for (final d in folders(p.join(from, 'journals'))) {
    final entries = read(d.path);
    // the entries are worth keeping without them
    final settings = _settings(File(p.join(d.path, 'journal.json')));
    if (entries.isEmpty && settings == null) continue;
    final name = p.basename(d.path);
    final journal = name != 'imported' && _id.hasMatch(name) ? name : entries.keys.map((e) => home[e]?.$1).nonNulls.firstOrNull ?? newId();
    final to = p.join(journals, journal);
    for (var MapEntry(key: id, value: folder) in entries.entries) {
      // another version gets a number, and restoring again finds it under that
      var as = id, known = false;
      for (var n = 2; !known && (home[as]?.$1 == journal || as != id && entries.containsKey(as)); n++) {
        known = home[as]?.$1 == journal && covers(entry(home[as]!.$2), entry(folder));
        if (!known) as = '$id-$n';
      }
      if (known) {
        here++;
        continue;
      }
      if (as != id) {
        final file = File(p.join(folder, 'entry.md'));
        file.writeAsStringSync(file.readAsStringSync().replaceFirst(RegExp(r'^id: .*', multiLine: true), 'id: $as'));
        id = as;
      }
      final day = p.relative(folder, from: d.path);
      final wanted = p.join(to, RegExp(r'^\d{4}/\d\d/\d\d/[^/]+$').hasMatch(day) ? day : p.join('restored', id));
      var place = wanted;
      for (var i = 2; FileSystemEntity.typeSync(place) != FileSystemEntityType.notFound; i++) {
        place = '$wanted-$i';
      }
      Directory(p.dirname(place)).createSync(recursive: true);
      Directory(folder).renameSync(place);
      home[id] = (journal, place);
      added++;
    }
    final guide = File(p.join(d.path, 'guide.json')), mine = File(p.join(to, 'guide.json'));
    if (guide.existsSync() && !mine.existsSync()) {
      Directory(to).createSync(recursive: true);
      guide.renameSync(mine.path);
    }
    // comes last, since a journal shows up with it, and one that can't be read hides its journal
    final file = File(p.join(to, 'journal.json'));
    if (_settings(file) == null) {
      // settings nobody can read may have said it was locked
      final locked = file.existsSync() || File(p.join(d.path, 'journal.json')).existsSync();
      await writeAtomic(
        file,
        const JsonEncoder.withIndent('  ').convert(settingsToJson(settings ?? JournalSettings('Restored journal', locked: locked))),
      );
    }
  }

  final packs = Directory(p.join(from, 'packs'));
  for (final f in packs.existsSync() ? packs.listSync(followLinks: false).whereType<File>() : const <File>[]) {
    final mine = File(p.join(root, 'packs', p.basename(f.path)));
    if (mine.existsSync()) continue;
    try {
      Pack.decode(f.readAsStringSync());
    } catch (_) {
      unreadable++;
      continue;
    }
    mine.parent.createSync(recursive: true);
    f.renameSync(mine.path);
  }
  return (added: added, here: here, unreadable: unreadable);
});
