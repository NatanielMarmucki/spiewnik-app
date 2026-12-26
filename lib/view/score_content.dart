import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/theme/app_colors.dart';
import 'package:spiewnik/theme/app_text_theme.dart';
import 'package:spiewnik/theme/score_colors.dart';
import 'package:spiewnik/theme/song_text_scale.dart';
import 'package:spiewnik/view/widgets/backing_bar.dart' show quietButton;
import 'package:spiewnik/view/widgets/song_content.dart';

/// A page of a song: the text, or the score when [showScore] is on (the note button in the app bar).
class SongPageBody extends StatelessWidget {
  final String content;

  /// The song and where its score comes from; null when there is no score to show.
  final ({int number, RemoteContent remote})? score;
  final bool showScore;

  /// The score was zoomed in (true) or is back at the full width; while zoomed in a swipe moves the score, not the page.
  final ValueChanged<bool>? onZoomChanged;

  const SongPageBody({
    super.key,
    required this.content,
    required this.score,
    required this.showScore,
    this.onZoomChanged,
  });

  @override
  Widget build(BuildContext context) {
    final score = this.score;
    if (score == null || !showScore) {
      return SongContent(content: content);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < ScoreContent.narrowBelow;
        return ScoreContent(
          key: ValueKey('score${score.number}$narrow'),
          number: score.number,
          remote: score.remote,
          narrow: narrow,
          onZoomChanged: onZoomChanged,
        );
      },
    );
  }
}

/// Shows the score instead of the text and back; filled while the score is shown.
class ScoreButton extends StatelessWidget {
  final bool active;
  final VoidCallback onPressed;

  const ScoreButton({super.key, required this.active, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return IconButton(
      tooltip: active ? 'Pokaż tekst' : 'Pokaż nuty lub akordy',
      onPressed: onPressed,
      // The circle is smaller than the button, which keeps its 48 dp for the finger.
      icon: Container(
        width: 32.0,
        height: 32.0,
        decoration: BoxDecoration(shape: BoxShape.circle, color: active ? colors.accent : null),
        child: Icon(Icons.music_note, size: active ? 20.0 : 24.0, color: active ? colors.onAccent : null),
      ),
    );
  }
}

/// The score, as wide as the screen; scrolls down and zooms with two fingers.
class ScoreContent extends StatefulWidget {
  /// Below this width the phone layout is used.
  static const double narrowBelow = 600.0;

  final int number;
  final RemoteContent remote;
  final bool narrow;
  final ValueChanged<bool>? onZoomChanged;

  const ScoreContent({super.key, required this.number, required this.remote, required this.narrow, this.onZoomChanged});

  @override
  State<ScoreContent> createState() => _ScoreContentState();
}

class _ScoreContentState extends State<ScoreContent> {
  static const double _maxScale = 4.0;

  final TransformationController _transform = TransformationController();
  String? _svg;
  bool _failed = false;
  bool _zoomed = false;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_onTransform);
    _load();
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _onTransform() {
    final zoomed = _transform.value.getMaxScaleOnAxis() > 1.01;
    if (zoomed != _zoomed) {
      _zoomed = zoomed;
      widget.onZoomChanged?.call(zoomed);
    }
  }

  Future<void> _load() async {
    final svg = await widget.remote.score(widget.number, narrow: widget.narrow);
    if (mounted) {
      setState(() {
        _svg = svg;
        _failed = svg == null;
      });
    }
  }

  void _retry() {
    setState(() => _failed = false);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return _ScoreError(onRetry: _retry);
    }
    final svg = _svg;
    if (svg == null) {
      return const _ScoreSkeleton();
    }
    return LayoutBuilder(
      builder: (context, constraints) => InteractiveViewer(
        transformationController: _transform,
        // As tall as the score is; the viewer moves it instead of a scroll view, which would compete with zooming.
        constrained: false,
        minScale: 1.0,
        maxScale: _maxScale,
        child: Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 24),
          child: SvgPicture.string(
            svg,
            width: constraints.maxWidth,
            colorMapper: ScoreColorMapper.of(context),
            // The words are drawn as shapes; a screen reader gets them from the text.
            semanticsLabel: 'Nuty lub akordy pieśni. Słowa przeczytasz po przełączeniu na tekst',
            placeholderBuilder: (_) => SizedBox(width: constraints.maxWidth, child: const _ScoreSkeleton()),
            errorBuilder: (context, error, stackTrace) => SizedBox(width: constraints.maxWidth, child: _ScoreError(onRetry: _retry)),
          ),
        ),
      ),
    );
  }
}

/// A few hairlines where the staves will be.
class _ScoreSkeleton extends StatelessWidget {
  const _ScoreSkeleton();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(SongTextScale.sideMargin, 24, SongTextScale.sideMargin, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < 6; i++)
            Container(margin: const EdgeInsets.only(bottom: 22), height: 10, color: context.appColors.line),
        ],
      ),
    );
  }
}

class _ScoreError extends StatelessWidget {
  final VoidCallback onRetry;

  const _ScoreError({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SongTextScale.sideMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_off_outlined, size: 32, color: colors.indexDots),
            const SizedBox(height: 12),
            Text(
              'Nie udało się wczytać nut lub akordów',
              style: TextStyle(
                fontFamily: AppFonts.serif,
                fontSize: 22,
                height: 1.2,
                color: Theme.of(context).colorScheme.onSurface,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Sprawdź połączenie z internetem.',
              style: TextStyle(fontFamily: AppFonts.ui, fontSize: 15, height: 1.45, color: colors.textSecondary),
              textAlign: TextAlign.center,
            ),
            TextButton(
              style: quietButton,
              onPressed: onRetry,
              child: Text(
                'Spróbuj ponownie',
                style: TextStyle(fontFamily: AppFonts.ui, fontSize: 15, fontWeight: FontWeight.w600, color: colors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
