/// Transposition of chords in the Polish notation (pure Dart, no Flutter).
///
/// Capital letter = major, lowercase = minor; `h`/`H` is B natural, `B`/`b` is B flat. Suffixes (`7`, `dim7`,
/// `sus4`, ...) stay untouched, the bass after `/` is transposed, and so is every chord of a joined mark
/// (`GC`, `CGa`). Anything the tokenizer does not recognize is left as it was, never thrown.
library;

const List<String> _sharpNames = ['C', 'Cis', 'D', 'Dis', 'E', 'F', 'Fis', 'G', 'Gis', 'A', 'B', 'H'];

/// Lowercase root name -> semitone. Flat spellings are accepted on input only.
const Map<String, int> _rootToPitch = {
  'c': 0, 'cis': 1, 'des': 1, 'd': 2, 'dis': 3, 'es': 3, 'e': 4, 'f': 5, 'fis': 6, 'ges': 6,
  'g': 7, 'gis': 8, 'as': 8, 'a': 9, 'b': 10, 'hes': 10, 'h': 11,
};

// Longest first, so Cis wins over C. `as`/`es` are guarded below against `Asus`/`Esus`.
final RegExp _root = RegExp(r'cis|dis|fis|gis|des|ges|hes|as|es|[cdefgabh]', caseSensitive: false);
final RegExp _suffix = RegExp(r'(?:maj|dim|sus|aug|add|\d|\+|-)+');
final RegExp _word = RegExp(r'[A-Za-z0-9+\-/#]+');

String _pitchName(int pitch, {required bool minor}) {
  final name = _sharpNames[pitch % 12];
  return minor ? name.toLowerCase() : name;
}

/// Reads one root at [at]; returns (pitch, isMinor, end) or null.
({int pitch, bool minor, int end})? _readRoot(String s, int at) {
  final m = _root.matchAsPrefix(s, at);
  if (m == null) {
    return null;
  }
  var text = m[0]!;
  // `Esus`, `Asus` are E/A + sus, not Es/As + us.
  if ((text.toLowerCase() == 'es' || text.toLowerCase() == 'as') && s.startsWith('us', at + 2)) {
    text = text.substring(0, 1);
  }
  final minor = text[0] == text[0].toLowerCase();
  return (pitch: _rootToPitch[text.toLowerCase()]!, minor: minor, end: at + text.length);
}

/// Transposes one chord word (`Fdim7/f`, `GC`); null when it is not entirely a chord.
String? _transposeWord(String word, int semitones) {
  final out = StringBuffer();
  var i = 0;
  while (i < word.length) {
    final root = _readRoot(word, i);
    if (root == null) {
      return null;
    }
    out.write(_pitchName(root.pitch + semitones, minor: root.minor));
    i = root.end;
    final suffix = _suffix.matchAsPrefix(word, i);
    if (suffix != null) {
      out.write(suffix[0]);
      i = suffix.end;
    }
    if (i < word.length && word[i] == '/') {
      final bass = _readRoot(word, i + 1);
      if (bass == null) {
        return null;
      }
      out.write('/${_pitchName(bass.pitch + semitones, minor: bass.minor)}');
      i = bass.end;
      final bassSuffix = _suffix.matchAsPrefix(word, i);
      if (bassSuffix != null) {
        out.write(bassSuffix[0]);
        i = bassSuffix.end;
      }
    }
  }
  return out.toString();
}

/// Transposes the chords in [chord] by [semitones] (reduced to -11..11, so 12 is a full cycle). Text that is not a chord (`na koniec`,
/// `(`, `→`) is kept; a word that does not parse is kept whole and reported to [onUnrecognized].
String transposeChord(String chord, int semitones, {void Function(String word)? onUnrecognized}) {
  final shift = semitones.remainder(12);
  // Also keeps flat spellings (As) as they were when nothing moves.
  if (shift == 0) {
    return chord;
  }
  return chord.replaceAllMapped(_word, (m) {
    final word = m[0]!;
    // Plain numbers (`7` in `E(7)`) are not chords and not worth reporting.
    if (RegExp(r'^[\d+\-]+$').hasMatch(word)) {
      return word;
    }
    final result = _transposeWord(word, shift);
    if (result == null) {
      onUnrecognized?.call(word);
      return word;
    }
    return result;
  });
}

/// Transposes the bracketed chords of ChordPro [text] (`[a]Gdy [G]idziesz`); `{...}` directives are left alone.
String transposeSong(String text, int semitones, {void Function(String word)? onUnrecognized}) {
  if (semitones.remainder(12) == 0) {
    return text;
  }
  return text.replaceAllMapped(RegExp(r'\[([^\[\]\n]*)\]'), (m) {
    return '[${transposeChord(m[1]!, semitones, onUnrecognized: onUnrecognized)}]';
  });
}
