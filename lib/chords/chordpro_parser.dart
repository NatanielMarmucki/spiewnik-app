/// Parser of the ChordPro subset used by the songbook (pure Dart).
///
/// `{title:}` and `{number:}` are metadata, `{comment:}` is a line of its own, `[chord]` stands right
/// before the character it is over. Whatever does not fit (an unclosed `[`, an unknown `{...}`) is plain text.
library;

/// A chord (may be null) and the text after it, up to the next chord.
class ChordSegment {
  final String? chord;
  final String text;

  const ChordSegment(this.chord, this.text);

  @override
  bool operator ==(Object other) => other is ChordSegment && other.chord == chord && other.text == text;

  @override
  int get hashCode => Object.hash(chord, text);

  @override
  String toString() => '[${chord ?? ''}]$text';
}

sealed class ChordProLine {
  const ChordProLine();
}

class BlankLine extends ChordProLine {
  const BlankLine();
}

class CommentLine extends ChordProLine {
  final String text;

  const CommentLine(this.text);
}

class LyricLine extends ChordProLine {
  final List<ChordSegment> segments;

  const LyricLine(this.segments);

  /// The segments cut into words: chords inside a word stay with it, so a long line can wrap between
  /// words without separating a chord from its syllable.
  List<List<ChordSegment>> get words {
    final result = <List<ChordSegment>>[];
    var current = <ChordSegment>[];
    void flush() {
      if (current.isNotEmpty) {
        result.add(current);
        current = <ChordSegment>[];
      }
    }

    for (final s in segments) {
      final parts = s.text.split(RegExp(r'\s+'));
      for (var i = 0; i < parts.length; i++) {
        if (i > 0) {
          flush();
        }
        if (parts[i].isNotEmpty || (i == 0 && s.chord != null)) {
          current.add(ChordSegment(i == 0 ? s.chord : null, parts[i]));
        }
      }
    }
    flush();
    return result;
  }
}

class ChordProSong {
  final String? title;
  final int? number;
  final List<ChordProLine> lines;

  const ChordProSong({this.title, this.number, required this.lines});
}

ChordProSong parseChordPro(String source) {
  String? title;
  int? number;
  final lines = <ChordProLine>[];
  for (final raw in source.split(RegExp(r'\r\n|\r|\n'))) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      // Never two blanks in a row, never one at the start.
      if (lines.isNotEmpty && lines.last is! BlankLine) {
        lines.add(const BlankLine());
      }
      continue;
    }
    final directive = RegExp(r'^\s*\{\s*(\w+)\s*:\s*(.*?)\s*\}\s*$').firstMatch(line);
    if (directive != null) {
      final value = directive[2]!;
      switch (directive[1]!.toLowerCase()) {
        case 'title':
          title = value;
          continue;
        case 'number':
          number = int.tryParse(value);
          continue;
        case 'comment':
          lines.add(CommentLine(value));
          continue;
      }
      // Unknown directive: shown as text below.
    }
    lines.add(LyricLine(_segments(line)));
  }
  while (lines.isNotEmpty && lines.last is BlankLine) {
    lines.removeLast();
  }
  return ChordProSong(title: title, number: number, lines: lines);
}

List<ChordSegment> _segments(String line) {
  final result = <ChordSegment>[];
  String? chord;
  final text = StringBuffer();
  var i = 0;
  while (i < line.length) {
    if (line[i] == '[') {
      final close = line.indexOf(']', i + 1);
      final nextOpen = line.indexOf('[', i + 1);
      if (close > i && (nextOpen < 0 || nextOpen > close)) {
        if (chord != null || text.isNotEmpty) {
          result.add(ChordSegment(chord, text.toString()));
          text.clear();
        }
        chord = line.substring(i + 1, close);
        i = close + 1;
        continue;
      }
    }
    text.write(line[i]);
    i++;
  }
  if (chord != null || text.isNotEmpty) {
    result.add(ChordSegment(chord, text.toString()));
  }
  return result;
}
