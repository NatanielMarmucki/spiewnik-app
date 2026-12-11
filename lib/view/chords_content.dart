import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spiewnik/chords/chord_transposer.dart';
import 'package:spiewnik/chords/chordpro_parser.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/font_size_model.dart';
import 'package:spiewnik/model/manifest.dart';
import 'package:spiewnik/theme/app_colors.dart';
import 'package:spiewnik/theme/song_text_scale.dart';
import 'package:spiewnik/view/audio_player_bar.dart';
import 'package:spiewnik/view/widgets/song_content.dart';

/// A page of a song: the text, or - when the manifest has chords for it - a „Tekst | Akordy” switch above it.
/// Without [remote] (tests, a failed setup) it is just [SongContent].
class SongPageBody extends StatelessWidget {
  final String content;

  /// Null for a user song, which has no chords.
  final int? number;
  final RemoteContent? remote;
  final bool chordsMode;
  final ValueChanged<bool> onModeChanged;

  const SongPageBody({
    super.key,
    required this.content,
    required this.number,
    required this.remote,
    required this.chordsMode,
    required this.onModeChanged,
  });

  @override
  Widget build(BuildContext context) {
    final remote = this.remote;
    final number = this.number;
    if (remote == null || number == null) {
      return SongContent(content: content);
    }
    return ValueListenableBuilder<Manifest>(
      valueListenable: remote.manifest,
      builder: (context, manifest, _) {
        final id = Manifest.idFor(number);
        final hasChords = manifest.hasChords(id);
        final hasAudio = manifest.hasAudio(id);
        if (!hasChords && !hasAudio) {
          return SongContent(content: content);
        }
        return Column(
          children: [
            if (hasChords)
              Padding(
                padding: const EdgeInsets.fromLTRB(SongTextScale.sideMargin, 8.0, SongTextScale.sideMargin, 0),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Tekst')),
                    ButtonSegment(value: true, label: Text('Akordy')),
                  ],
                  selected: {chordsMode},
                  onSelectionChanged: (s) => onModeChanged(s.single),
                ),
              ),
            if (hasAudio) AudioPlayerBar(key: ValueKey('audio$number'), number: number, remote: remote),
            Expanded(
              child: hasChords && chordsMode
                  ? ChordsContent(key: ValueKey('chords$number'), number: number, remote: remote)
                  : SongContent(content: content),
            ),
          ],
        );
      },
    );
  }
}

/// Chords over the text, with transposition (remembered per song), capo, font size and a switch to hide the chords.
class ChordsContent extends StatefulWidget {
  final int number;
  final RemoteContent remote;

  const ChordsContent({super.key, required this.number, required this.remote});

  @override
  State<ChordsContent> createState() => _ChordsContentState();
}

class _ChordsContentState extends State<ChordsContent> {
  ChordProSong? _song;
  bool _failed = false;
  int _transpose = 0;
  int _capo = 0;
  bool _showChords = true;

  String get _prefKey => 'chordTranspose.${Manifest.idFor(widget.number)}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(_prefKey) ?? 0;
    final text = await widget.remote.chords(widget.number);
    if (!mounted) {
      return;
    }
    setState(() {
      _transpose = saved.clamp(-11, 11);
      _song = text == null ? null : parseChordPro(text);
      _failed = text == null;
    });
  }

  Future<void> _setTranspose(int value) async {
    setState(() => _transpose = value.clamp(-11, 11));
    final prefs = await SharedPreferences.getInstance();
    if (_transpose == 0) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setInt(_prefKey, _transpose);
    }
  }

  @override
  Widget build(BuildContext context) {
    final song = _song;
    if (_failed) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24.0),
          child: Text('Nie udało się wczytać akordów. Sprawdź połączenie z internetem.', textAlign: TextAlign.center),
        ),
      );
    }
    if (song == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final scale = context.watch<FontSizeModel>().songTextScale;
    final shift = _transpose - _capo;
    final first = song.lines.whereType<LyricLine>().expand((l) => l.segments).map((s) => s.chord).whereType<String>();
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: scale.maxColumnWidth),
        child: ListView(
          padding: EdgeInsets.symmetric(horizontal: SongTextScale.sideMargin, vertical: scale.blockGap / 2),
          children: [
            _Toolbar(
              transpose: _transpose,
              capo: _capo,
              chordsShown: _showChords,
              capoKey: _capo > 0 && first.isNotEmpty ? transposeChord(first.first, shift) : null,
              onTranspose: (d) => _setTranspose(_transpose + d),
              onReset: () => _setTranspose(0),
              onCapo: (v) => setState(() => _capo = v.clamp(0, 11)),
              onToggleChords: (v) => setState(() => _showChords = v),
            ),
            SizedBox(height: scale.blockGap / 2),
            for (final line in song.lines) _Line(line: line, scale: scale, shift: shift, showChords: _showChords),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final ChordProLine line;
  final SongTextScale scale;
  final int shift;
  final bool showChords;

  const _Line({required this.line, required this.scale, required this.shift, required this.showChords});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final body = scale.textStyle(color: color);
    switch (line) {
      case BlankLine():
        return SizedBox(height: scale.blockGap / 2);
      case CommentLine(:final text):
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2.0),
          child: Text(text, style: body.copyWith(fontStyle: FontStyle.italic)),
        );
      case LyricLine(:final words):
        final chordStyle = body.copyWith(
          fontWeight: FontWeight.bold,
          fontSize: scale.size * 0.85,
          height: 1.2,
          color: context.appColors.accent,
        );
        return Wrap(
          spacing: scale.size * 0.3,
          children: [
            for (final word in words)
              Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final s in word)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (showChords)
                          Padding(
                            // A little room so neighboring chords do not touch.
                            padding: const EdgeInsets.only(right: 4.0),
                            child: Text(s.chord == null ? ' ' : transposeChord(s.chord!, shift), style: chordStyle),
                          ),
                        Text(s.text, style: body),
                      ],
                    ),
                ],
              ),
          ],
        );
    }
  }
}

class _Toolbar extends StatelessWidget {
  final int transpose;
  final int capo;
  final bool chordsShown;
  final String? capoKey;
  final ValueChanged<int> onTranspose;
  final VoidCallback onReset;
  final ValueChanged<int> onCapo;
  final ValueChanged<bool> onToggleChords;

  const _Toolbar({
    required this.transpose,
    required this.capo,
    required this.chordsShown,
    required this.capoKey,
    required this.onTranspose,
    required this.onReset,
    required this.onCapo,
    required this.onToggleChords,
  });

  @override
  Widget build(BuildContext context) {
    final fontSize = context.watch<FontSizeModel>();
    final style = Theme.of(context).textTheme.labelLarge;
    Widget stepper(String label, String value, VoidCallback minus, VoidCallback plus) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(tooltip: '$label −', onPressed: minus, icon: const Icon(Icons.remove)),
            Text('$label $value', style: style),
            IconButton(tooltip: '$label +', onPressed: plus, icon: const Icon(Icons.add)),
          ],
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            stepper('Tonacja', transpose > 0 ? '+$transpose' : '$transpose', () => onTranspose(-1), () => onTranspose(1)),
            if (transpose != 0) TextButton(onPressed: onReset, child: const Text('Reset')),
            stepper('Kapodaster', '$capo', () => onCapo(capo - 1), () => onCapo(capo + 1)),
            stepper(
              'Tekst',
              '${fontSize.fontSize.round()}',
              () => fontSize.setFontSize(fontSize.fontSize - 1),
              () => fontSize.setFontSize(fontSize.fontSize + 1),
            ),
          ],
        ),
        if (capoKey != null) Text('Zagraj w tonacji $capoKey z kapodastrem na $capo progu.', style: style),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Pokaż akordy'),
          value: chordsShown,
          onChanged: onToggleChords,
        ),
      ],
    );
  }
}
