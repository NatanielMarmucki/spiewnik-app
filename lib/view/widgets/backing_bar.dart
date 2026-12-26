import 'package:flutter/material.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/theme/app_colors.dart';
import 'package:spiewnik/theme/app_text_theme.dart';
import 'package:spiewnik/theme/song_text_scale.dart';
import 'package:spiewnik/viewmodel/backing_viewmodel.dart';

/// Buttons here have neither the grey ripple nor the system click sound.
final ButtonStyle quietButton = TextButton.styleFrom(
  splashFactory: NoSplash.splashFactory,
  enableFeedback: false,
  overlayColor: Colors.transparent,
);

String _time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

String _megabytes(int bytes) => '${(bytes / 1000000).toStringAsFixed(1).replaceAll('.', ',')} MB';

TextStyle _ui(BuildContext context, {double size = 13.5, FontWeight weight = FontWeight.w500, Color? color}) =>
    TextStyle(
      fontFamily: AppFonts.ui,
      fontSize: size,
      fontWeight: weight,
      height: 1.2,
      color: color ?? context.appColors.accent,
      fontFeatures: tabularFigures,
    );

/// The backing track of the shown song, one row above the bottom bars: download, progress, or
/// play/pause with a position slider and the time. Owns its [BackingViewModel], so the sound stops when the
/// song is turned away from (the screen gives the bar a key per song).
class BackingBar extends StatefulWidget {
  final int number;
  final RemoteContent remote;

  const BackingBar({super.key, required this.number, required this.remote});

  @override
  State<BackingBar> createState() => _BackingBarState();
}

class _BackingBarState extends State<BackingBar> {
  late final BackingViewModel vm = BackingViewModel(remote: widget.remote, number: widget.number);

  /// Where the thumb is while it is dragged; the player is moved once, on release.
  double? _dragged;

  @override
  void dispose() {
    vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: ListenableBuilder(
        listenable: vm,
        builder: (context, _) {
          if (vm.phase == BackingPhase.checking) {
            return const SizedBox.shrink();
          }
          return ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            // Beside the camera cutout when the phone is held sideways.
            child: SafeArea(
              top: false,
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: SongTextScale.sideMargin - 6),
                child: _content(context),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _content(BuildContext context) {
    final colors = context.appColors;
    final compact = isCompactTextScale(context);
    final asset = vm.asset;
    final error = vm.error;
    final body = TextStyle(fontFamily: AppFonts.ui, fontSize: 14, height: 1.45, color: colors.textSecondary);

    if (error != null) {
      return Row(children: [
        Icon(Icons.error_outline, size: 20, color: colors.destructive),
        const SizedBox(width: 10),
        Expanded(child: Text(error, style: body)),
        _Tap(label: 'Ponów', onTap: vm.retry, child: Text('Ponów', style: _ui(context, size: 14.5, weight: FontWeight.w600))),
      ]);
    }
    switch (vm.phase) {
      case BackingPhase.checking:
        return const SizedBox.shrink();
      case BackingPhase.remote:
        final size = asset == null ? '' : _megabytes(asset.size);
        return Align(
          alignment: Alignment.centerLeft,
          child: _Tap(
            label: 'Odtwórz podkład, $size. Najpierw zostanie pobrany',
            onTap: vm.download,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.download_outlined, size: 20, color: colors.accent),
              const SizedBox(width: 8),
              Text(compact ? 'Podkład' : 'Podkład $size', style: _ui(context, size: 14.5, weight: FontWeight.w600)),
            ]),
          ),
        );
      case BackingPhase.downloading:
        final percent = (vm.progress * 100).round();
        return Row(children: [
          SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(value: vm.progress, strokeWidth: 2, color: colors.accent, backgroundColor: colors.line),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              liveRegion: percent % 10 == 0,
              label: 'Pobieranie podkładu, $percent procent',
              excludeSemantics: true,
              child: Text('Pobieranie… $percent%', style: _ui(context, size: 14.5, color: colors.textSecondary)),
            ),
          ),
          _Tap(label: 'Anuluj pobieranie', onTap: vm.cancelDownload, child: Text('Anuluj', style: _ui(context, size: 14.5, weight: FontWeight.w600))),
        ]);
      case BackingPhase.ready:
        final max = vm.duration.inMilliseconds.toDouble();
        final value = (_dragged ?? vm.position.inMilliseconds.toDouble()).clamp(0, max <= 0 ? 1 : max).toDouble();
        final shown = Duration(milliseconds: value.round());
        return Row(children: [
          _Tap(
            label: vm.playing ? 'Wstrzymaj podkład' : 'Odtwórz podkład',
            onTap: vm.togglePlay,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.accent, width: 1.5)),
              child: Icon(vm.playing ? Icons.pause : Icons.play_arrow, size: 17, color: colors.accent),
            ),
          ),
          Expanded(
            child: Semantics(
              label: 'Pozycja odtwarzania',
              value: '${_time(shown)} z ${_time(vm.duration)}',
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  activeTrackColor: colors.accent,
                  inactiveTrackColor: colors.line,
                  thumbColor: colors.accent,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                child: Slider(
                  value: value,
                  max: max <= 0 ? 1 : max,
                  onChanged: max <= 0 ? null : (v) => setState(() => _dragged = v),
                  onChangeEnd: (v) {
                    vm.seek(Duration(milliseconds: v.round()));
                    setState(() => _dragged = null);
                  },
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              compact ? _time(shown) : '${_time(shown)} / ${_time(vm.duration)}',
              style: _ui(context, size: 13, color: colors.textSecondary),
            ),
          ),
        ]);
    }
  }
}

/// A tap target of at least 48 x 48 with a semantic label, without ripple or click sound.
class _Tap extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Widget child;

  const _Tap({required this.label, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Center(child: child)),
        ),
      ),
    );
  }
}
