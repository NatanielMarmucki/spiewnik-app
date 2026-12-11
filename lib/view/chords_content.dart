import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';
import 'package:spiewnik/chords/chord_transposer.dart';
import 'package:spiewnik/chords/chordpro_parser.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/app_settings_model.dart';
import 'package:spiewnik/model/font_size_model.dart';
import 'package:spiewnik/model/manifest.dart';
import 'package:spiewnik/theme/app_colors.dart';
import 'package:spiewnik/theme/app_text_theme.dart';
import 'package:spiewnik/theme/song_text_scale.dart';
import 'package:spiewnik/view/widgets/backing_button.dart';
import 'package:spiewnik/view/widgets/song_content.dart';
import 'package:spiewnik/viewmodel/backing_viewmodel.dart';

/// A page of a song. With chords or a backing track in the manifest there is one row above the text (the
/// „Tekst | Akordy” tabs on the left, the backing track on the right); otherwise it is just [SongContent].
/// The tone and size dock of the chords view lives in the screen's bottom bar (see [ChordsDock]).
/// Without [remote] (tests, a failed setup) it is just [SongContent].
class SongPageBody extends StatefulWidget {
  final String content;

  /// Null for a user song, which has neither chords nor a backing track.
  final int? number;
  final RemoteContent? remote;
  final bool chordsMode;

  /// Semitones, for the chords view.
  final int transpose;
  final ValueChanged<bool> onModeChanged;

  const SongPageBody({
    super.key,
    required this.content,
    required this.number,
    required this.remote,
    required this.chordsMode,
    required this.onModeChanged,
    this.transpose = 0,
  });

  @override
  State<SongPageBody> createState() => _SongPageBodyState();
}

class _SongPageBodyState extends State<SongPageBody> {
  BackingViewModel? _backing;

  @override
  void dispose() {
    _backing?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remote = widget.remote;
    final number = widget.number;
    if (remote == null || number == null) {
      return SongContent(content: widget.content);
    }
    final chordsEnabled = context.watch<AppSettingsModel>().chordsEnabled;
    return ValueListenableBuilder<Manifest>(
      valueListenable: remote.manifest,
      builder: (context, manifest, _) {
        final id = Manifest.idFor(number);
        final hasChords = chordsEnabled && manifest.hasChords(id);
        final hasAudio = manifest.hasAudio(id);
        if (!hasChords && !hasAudio) {
          return SongContent(content: widget.content);
        }
        final backing = hasAudio ? (_backing ??= BackingViewModel(remote: remote, number: number)) : null;
        return Column(
          children: [
            _TopRow(
              showTabs: hasChords,
              chordsMode: widget.chordsMode,
              onModeChanged: widget.onModeChanged,
              backing: backing,
            ),
            if (backing != null) BackingErrorBanner(viewModel: backing),
            Expanded(
              child: hasChords && widget.chordsMode
                  ? ChordsContent(key: ValueKey('chords$number'), number: number, remote: remote, transpose: widget.transpose)
                  : SongContent(content: widget.content),
            ),
          ],
        );
      },
    );
  }
}

/// The only row above the text: min 48 dp, a hairline below it, and a 2 dp progress line on that edge.
class _TopRow extends StatelessWidget {
  final bool showTabs;
  final bool chordsMode;
  final ValueChanged<bool> onModeChanged;
  final BackingViewModel? backing;

  const _TopRow({required this.showTabs, required this.chordsMode, required this.onModeChanged, required this.backing});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: SongTextScale.sideMargin - 6),
        child: Row(
          children: [
            if (showTabs) ...[
              _Tab(label: 'Tekst', selected: !chordsMode, onTap: () => onModeChanged(false)),
              const SizedBox(width: 8),
              _Tab(label: 'Akordy', selected: chordsMode, onTap: () => onModeChanged(true)),
            ],
            const Spacer(),
            if (backing != null) BackingButton(viewModel: backing!),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: colors.line))),
      child: Stack(
        children: [
          row,
          if (backing != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: ListenableBuilder(
                listenable: backing!,
                builder: (context, _) => Align(
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: backing!.fraction,
                    child: Container(height: 2, color: colors.accent),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Tab({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
            behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: AppFonts.ui,
                    fontSize: 15,
                    height: 1.2,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected ? colors.accent : colors.textSecondary,
                  ),
                ),
                if (selected) Positioned(left: 0, right: 0, bottom: 0, child: Container(height: 2, color: colors.accent)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chords over the text. [transpose] is in semitones.
class ChordsContent extends StatefulWidget {
  final int number;
  final RemoteContent remote;
  final int transpose;

  const ChordsContent({super.key, required this.number, required this.remote, this.transpose = 0});

  @override
  State<ChordsContent> createState() => _ChordsContentState();
}

class _ChordsContentState extends State<ChordsContent> {
  ChordProSong? _song;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final text = await widget.remote.chords(widget.number);
    if (mounted) {
      setState(() {
        _song = text == null ? null : parseChordPro(text);
        _failed = text == null;
      });
    }
  }

  void _retry() {
    setState(() => _failed = false);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ui = TextStyle(fontFamily: AppFonts.ui, fontSize: 15, height: 1.45, color: colors.textSecondary);
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(SongTextScale.sideMargin),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.music_off_outlined, size: 32, color: colors.indexDots),
            const SizedBox(height: 12),
            Text('Nie udało się wczytać akordów', style: TextStyle(fontFamily: AppFonts.serif, fontSize: 22, height: 1.2, color: Theme.of(context).colorScheme.onSurface), textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text('Sprawdź połączenie z internetem.', style: ui, textAlign: TextAlign.center),
            TextButton(style: quietButton, onPressed: _retry, child: Text('Spróbuj ponownie', style: TextStyle(fontFamily: AppFonts.ui, fontSize: 15, fontWeight: FontWeight.w600, color: colors.accent))),
          ]),
        ),
      );
    }
    final song = _song;
    if (song == null) {
      // A skeleton: a few hairlines where the text will be.
      return Padding(
        padding: const EdgeInsets.fromLTRB(SongTextScale.sideMargin, 24, SongTextScale.sideMargin, 0),
        child: Column(children: [for (var i = 0; i < 6; i++) Container(margin: const EdgeInsets.only(bottom: 22), height: 10, color: colors.line)]),
      );
    }
    final scale = context.watch<FontSizeModel>().songTextScale;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: scale.maxColumnWidth),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(SongTextScale.sideMargin, 12, SongTextScale.sideMargin, 24),
          children: [for (final line in song.lines) _Line(line: line, size: scale.size, shift: widget.transpose)],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  final ChordProLine line;
  final double size;
  final int shift;

  const _Line({required this.line, required this.size, required this.shift});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final scaler = MediaQuery.textScalerOf(context);
    final onSurface = Theme.of(context).colorScheme.onSurface;
    TextStyle serif(double s, double h, Color c) =>
        TextStyle(fontFamily: AppFonts.serif, fontSize: s, height: h, fontWeight: FontWeight.w400, color: c);
    switch (line) {
      case BlankLine():
        return SizedBox(height: scaler.scale(size) * 0.9);
      case CommentLine(:final text):
        return Padding(
          padding: EdgeInsets.only(bottom: scaler.scale(size) * 0.3),
          child: Text(text, style: serif(size * 0.95, 1.5, colors.textSecondary).copyWith(fontStyle: FontStyle.italic)),
        );
      case LyricLine(:final words, :final segments):
        final chordSize = size * 0.85;
        final chordStyle = TextStyle(
          fontFamily: AppFonts.ui,
          fontSize: chordSize,
          height: 1.25,
          fontWeight: FontWeight.w600,
          color: colors.accent,
        );
        final chordHeight = scaler.scale(chordSize) * 1.25;
        final s = scaler.scale(size);
        final chords = [for (final seg in segments) if (seg.chord != null) transposeChord(seg.chord!, shift)];
        return Padding(
          padding: EdgeInsets.only(bottom: s * 0.3),
          child: Semantics(
            // The line reads as plain text; the chords are read on request.
            label: segments.map((seg) => seg.text).join(),
            excludeSemantics: true,
            customSemanticsActions: {
              const CustomSemanticsAction(label: 'Przeczytaj akordy'): () {
                SemanticsService.sendAnnouncement(View.of(context), chords.join(', '), TextDirection.ltr);
              },
            },
            child: Wrap(
              spacing: s * 0.26,
              runSpacing: s * 0.12,
              children: [
                for (final word in words)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final seg in word)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              height: chordHeight,
                              child: seg.chord == null
                                  ? null
                                  : Padding(
                                      padding: EdgeInsets.only(right: s * 0.3 < 6 ? 6 : s * 0.3),
                                      child: Text(transposeChord(seg.chord!, shift), style: chordStyle),
                                    ),
                            ),
                            Text(seg.text, style: serif(size, 1.4, onSurface)),
                          ],
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
    }
  }
}
