import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

Playback? _live;

/// Makes [next] the only thing playing. Null just silences the last one, before recording.
Future<void> playAlone(Playback? next) async {
  final last = _live;
  _live = next;
  if (last != null && last != next) await last.pause();
}

/// One voice note being played, with a position that moves evenly.
/// The phone reports positions late and in uneven steps, so they only steer this one.
class Playback extends ChangeNotifier {
  Playback(this.file, this.length, {this.at = Duration.zero, this.restAtEnd = false});
  final File file;
  Duration length, at;

  /// Whether it rests at its end when finished, instead of returning to the start.
  final bool restAtEnd;
  bool playing = false;
  double speed = 1;

  AudioPlayer? _player;
  Future<AudioPlayer>? _loading;
  final _subs = <StreamSubscription<Object?>>[];
  final _clock = Stopwatch()..start();
  Duration _last = Duration.zero, _settled = Duration.zero;
  // while a finger or a seek moves the position, reports of the old one are ignored
  bool _held = false, _gone = false;
  int _seeks = 0;

  void _tell() {
    if (!_gone) notifyListeners();
  }

  // the player is made on first use, so showing a voice note costs nothing
  Future<AudioPlayer> _ready() => _loading ??= () async {
    // keeps the note loaded at its end, so it can be played again
    final p = _player = AudioPlayer()..setReleaseMode(ReleaseMode.stop);
    _subs
      ..add(p.onPositionChanged.listen(heard))
      ..add(p.onDurationChanged.listen((d) {
        if (length > Duration.zero || d == Duration.zero) return;
        length = d;
        _tell();
      }))
      ..add(p.onPlayerStateChanged.listen((s) {
        _last = _clock.elapsed;
        if (playing == (s == PlayerState.playing)) return;
        playing = s == PlayerState.playing;
        _tell();
      }))
      ..add(p.onPlayerComplete.listen((_) {
        at = restAtEnd ? length : Duration.zero;
        _tell();
      }));
    // the player reports the start while it loads, which must not undo a place already chosen
    _seeks++;
    try {
      await p.setSource(DeviceFileSource(file.path));
      await p.setPlaybackRate(speed);
      if (at > Duration.zero) await p.seek(at);
    } finally {
      _seeks--;
    }
    return p;
  }();

  Future<void> toggle() async {
    if (playing) return pause();
    playing = true;
    final rewound = at >= length - const Duration(milliseconds: 100) ? seek(Duration.zero) : null;
    _tell();
    try {
      // claimed before loading, so leaving the page meanwhile stops it too
      await playAlone(this);
      if (!playing || _gone) return;
      final p = await _ready();
      await rewound;
      if (!playing || _gone) return;
      _settled = _clock.elapsed + const Duration(milliseconds: 500);
      await p.resume();
    } catch (_) {
      // the next tap starts from a fresh player
      _loading = null;
      unawaited(_player?.dispose().catchError((_) {}));
      _player = null;
      playing = false;
      _tell();
    }
  }

  Future<void> pause() async {
    playing = false;
    _tell();
    await _player?.pause().catchError((_) {});
  }

  /// Follows a finger without touching the sound, until [drop].
  void drag(Duration to) {
    _held = true;
    at = _within(to);
    _tell();
  }

  void drop() {
    _held = false;
    seek(at);
  }

  Future<void> seek(Duration to) async {
    at = _within(to);
    _tell();
    final p = _player;
    if (p == null) return;
    _seeks++;
    await p.seek(at).catchError((_) {});
    _seeks--;
    _last = _clock.elapsed;
    _settled = _last + const Duration(milliseconds: 500);
  }

  Future<void> setSpeed(double to) async {
    speed = to;
    _tell();
    await _player?.setPlaybackRate(to).catchError((_) {});
  }

  Duration _within(Duration d) => d < Duration.zero ? Duration.zero : (d > length ? length : d);

  /// Takes in a position the player reported.
  @visibleForTesting
  void heard(Duration d) {
    final now = _clock.elapsed, step = now - _last;
    _last = now;
    if (_held || _seeks > 0 || !playing) return;
    final next = at + step * speed;
    final off = d - next;
    if (off.abs() < const Duration(milliseconds: 300)) {
      // small differences are closed a little at a time, so the thumb never jumps
      final to = _within(next + off * .1);
      if (to > at) at = to;
    } else if (now < _settled || off < Duration.zero && off > const Duration(seconds: -1)) {
      // the sound starts a little late, and right after a seek its old place may still be reported
      return;
    } else {
      at = _within(d);
    }
    _tell();
  }

  @override
  void dispose() {
    _gone = true;
    if (_live == this) _live = null;
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }
}
