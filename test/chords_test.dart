import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:spiewnik/chords/chord_transposer.dart';
import 'package:spiewnik/chords/chordpro_parser.dart';
import 'package:spiewnik/model/manifest.dart';

void main() {
  group('transposeChord', () {
    test('basic steps', () {
      expect(transposeChord('a', 1), 'b');
      expect(transposeChord('C', 2), 'D');
      expect(transposeChord('h', 2), 'cis');
      expect(transposeChord('H', 1), 'C');
      expect(transposeChord('B', 2), 'C');
      expect(transposeChord('E', 1), 'F');
      expect(transposeChord('C', -1), 'H');
      expect(transposeChord('Fis', 1), 'G');
    });

    test('suffix, bass, brackets, arrow, joined chords', () {
      expect(transposeChord('Fdim7/f', 2), 'Gdim7/g');
      expect(transposeChord('D/fis', 1), 'Dis/g');
      expect(transposeChord('(A)', 2), '(H)');
      expect(transposeChord('a(na koniec C)', 2), 'h(na koniec D)');
      expect(transposeChord('E(7)', 1), 'F(7)');
      expect(transposeChord('→G', 2), '→A');
      expect(transposeChord('GC', 2), 'AD');
      expect(transposeChord('CGa', 2), 'DAh');
      expect(transposeChord('Cis7', 1), 'D7');
      expect(transposeChord('Esus4', 2), 'Fissus4');
      expect(transposeChord('Gadd9', 2), 'Aadd9');
    });

    test('flat spellings are read, unknown text is kept and reported', () {
      expect(transposeChord('As', 1), 'A');
      expect(transposeChord('es', 1), 'e');
      final bad = <String>[];
      expect(transposeChord('Xyz', 2, onUnrecognized: bad.add), 'Xyz');
      expect(bad, ['Xyz']);
    });

    test('a full cycle gives the original', () {
      for (final c in ['a', 'C', 'Fdim7/f', 'd/hdim', '(A)', '→G', 'GC', 'As', 'Xyz', 'a(na koniec C)']) {
        expect(transposeChord(c, 12), c);
        var x = c;
        for (var i = 0; i < 12; i++) {
          x = transposeChord(x, 1);
        }
        if (!c.startsWith('As') && c != 'Xyz') expect(x, c, reason: c);
      }
    });
  });

  group('parseChordPro', () {
    test('plain line, chord at the end, comment, repeats, metadata', () {
      final s = parseChordPro('{title: T}\n{number: 923}\n\n[a]Gdy [G]sam [a]\n{comment: Przejście: F}\n|: x :|\n');
      expect(s.title, 'T');
      expect(s.number, 923);
      final l = s.lines;
      expect((l[0] as LyricLine).segments,
          [const ChordSegment('a', 'Gdy '), const ChordSegment('G', 'sam '), const ChordSegment('a', '')]);
      expect((l[1] as CommentLine).text, 'Przejście: F');
      expect((l[2] as LyricLine).segments.single.text, '|: x :|');
    });

    test('unclosed bracket and unknown directive stay text', () {
      final s = parseChordPro('ab [C cd\n{foo: bar}');
      expect((s.lines[0] as LyricLine).segments.single, const ChordSegment(null, 'ab [C cd'));
      expect((s.lines[1] as LyricLine).segments.single.text, '{foo: bar}');
    });

    test('words keep a chord with its syllable', () {
      final line = parseChordPro('All[C]eluja, [G]cie [d]').lines.single as LyricLine;
      expect(line.words.map((w) => w.join()), ['[]All[C]eluja,', '[G]cie', '[d]']);
    });
  });

  group('Manifest', () {
    test('tolerates garbage', () {
      expect(Manifest.fromJson('x').audio, isEmpty);
      final m = Manifest.fromJson({
        'baseUrl': 'https://x/',
        'audio': {'0014': {'file': 'audio/0014-v1.mp3', 'size': 5}, 'bad': 3},
        'chords': 'oops',
        'new': 1,
      });
      expect(m.hasAudio('0014'), isTrue);
      expect(m.audioUrl('0014'), 'https://x/audio/0014-v1.mp3');
      expect(m.hasChords('0001'), isFalse);
      expect(Manifest.idFor(1), '0001');
      expect(Manifest.idFor(1604), '1604');
    });
  });

  test('every sample .cho parses and survives a 12 semitone cycle', () {
    final unrecognized = <String>{};
    final files = Directory('test/assets/chordpro').listSync().whereType<File>().where((f) => f.path.endsWith('.cho'));
    expect(files, isNotEmpty);
    for (final f in files) {
      final text = f.readAsStringSync();
      expect(() => parseChordPro(text), returnsNormally);
      for (var n = -11; n <= 11; n++) {
        expect(() => transposeSong(text, n, onUnrecognized: unrecognized.add), returnsNormally);
      }
      expect(transposeSong(text, 12), text);
      var x = text;
      for (var i = 0; i < 12; i++) {
        x = transposeSong(x, 1);
      }
      expect(x, text, reason: f.path);
    }
    // ignore: avoid_print
    print('Unrecognized chord words: ${(unrecognized.toList()..sort()).join(', ')}');
  });
}
