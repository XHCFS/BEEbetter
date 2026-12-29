/// The BERT WordPiece tokenizer (uncased), as used by the text mood model.
class WordPiece {
  WordPiece(String vocab) {
    for (final (i, token) in vocab.split('\n').indexed) {
      if (token.isNotEmpty) _ids[token] = i;
    }
  }

  final _ids = <String, int>{};
  int get _unk => _ids['[UNK]']!;

  /// Token ids wrapped in [CLS] and [SEP], cut to [max] like the Python tokenizer's truncation.
  List<int> encode(String text, {int max = 128}) {
    final ids = <int>[for (final word in _words(text)) ..._piece(word)];
    return [_ids['[CLS]']!, ...ids.take(max - 2), _ids['[SEP]']!];
  }

  Iterable<String> _words(String text) sync* {
    final buf = StringBuffer();
    for (final rune in _strip(text.toLowerCase()).runes) {
      final c = String.fromCharCode(rune);
      if (rune == 0 || rune == 0xFFFD || _control(rune)) continue;
      if (_space(rune)) {
        if (buf.isNotEmpty) yield buf.toString();
        buf.clear();
      } else if (_punct(rune) || _cjk(rune)) {
        if (buf.isNotEmpty) yield buf.toString();
        buf.clear();
        yield c;
      } else {
        buf.write(c);
      }
    }
    if (buf.isNotEmpty) yield buf.toString();
  }

  List<int> _piece(String word) {
    if (word.runes.length > 100) return [_unk];
    final out = <int>[];
    final chars = word.runes.toList();
    var start = 0;
    while (start < chars.length) {
      var end = chars.length;
      int? found;
      while (start < end) {
        final sub = (start > 0 ? '##' : '') + String.fromCharCodes(chars.sublist(start, end));
        if (_ids[sub] case final id?) {
          found = id;
          break;
        }
        end--;
      }
      if (found == null) return [_unk];
      out.add(found);
      start = end;
    }
    return out;
  }

  // accents are removed by decomposing common Latin letters, as BERT's NFD-and-drop-marks step does
  static String _strip(String s) {
    const from = 'àáâãäåāăąçćčďèéêëēĕėęěìíîïīĭįıñńňòóôõöøōŏőùúûüūŭůűųýÿźżž';
    const to = 'aaaaaaaaacccdeeeeeeeeeiiiiiiiinnnoooooooooouuuuuuuuuyyzzz';
    final b = StringBuffer();
    for (final r in s.runes) {
      if (r >= 0x300 && r <= 0x36F) continue;
      final i = from.indexOf(String.fromCharCode(r));
      b.write(i >= 0 ? to[i] : String.fromCharCode(r));
    }
    return b.toString();
  }

  static bool _space(int r) => r == 0x20 || r == 0x09 || r == 0x0A || r == 0x0D || r == 0xA0 || r == 0x3000 || (r >= 0x2000 && r <= 0x200A);
  static bool _control(int r) => (r < 0x20 && r != 0x09 && r != 0x0A && r != 0x0D) || (r >= 0x7F && r < 0xA0);
  static bool _punct(int r) =>
      (r >= 33 && r <= 47) || (r >= 58 && r <= 64) || (r >= 91 && r <= 96) || (r >= 123 && r <= 126) ||
      (r >= 0x2010 && r <= 0x2027) || (r >= 0x2030 && r <= 0x205E) || (r >= 0x3001 && r <= 0x3003) || r == 0xA1 || r == 0xBF || r == 0xAB || r == 0xBB;
  static bool _cjk(int r) => (r >= 0x4E00 && r <= 0x9FFF) || (r >= 0x3400 && r <= 0x4DBF) || (r >= 0xF900 && r <= 0xFAFF);
}
