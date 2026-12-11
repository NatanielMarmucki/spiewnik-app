import 'package:flutter/material.dart';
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

/// The backing-track control on the right of the top row: download, progress ring, play/pause with the time,
/// or an error mark. Tapping the time or the ring opens the sheet.
class BackingButton extends StatefulWidget {
  final BackingViewModel viewModel;

  const BackingButton({super.key, required this.viewModel});

  @override
  State<BackingButton> createState() => _BackingButtonState();
}

class _BackingButtonState extends State<BackingButton> {
  PersistentBottomSheetController? _sheet;

  BackingViewModel get vm => widget.viewModel;

  @override
  void dispose() {
    // The sheet belongs to the screen, not to the page: it goes when the song is turned away from.
    try {
      _sheet?.close();
    } catch (_) {}
    super.dispose();
  }

  void _openSheet() {
    if (_sheet != null) {
      return;
    }
    final controller = Scaffold.of(context).showBottomSheet(
      (context) => BackingSheet(viewModel: vm, onClose: () => _sheet?.close()),
      enableDrag: false,
    );
    _sheet = controller;
    controller.closed.then((_) => _sheet = null);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: vm,
      builder: (context, _) {
        final compact = isCompactTextScale(context);
        final colors = context.appColors;
        final asset = vm.asset;
        switch (vm.phase) {
          case BackingPhase.checking:
            return const SizedBox.shrink();
          case BackingPhase.remote:
            if (vm.error != null) {
              return _Tap(
                label: 'Podkład niedostępny. Dotknij, aby spróbować ponownie',
                onTap: vm.retry,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.error_outline, size: 20, color: colors.destructive),
                  if (!compact) ...[const SizedBox(width: 6), Text('Podkład', style: _ui(context, color: colors.textSecondary))],
                ]),
              );
            }
            final size = asset == null ? '' : _megabytes(asset.size);
            return _Tap(
              label: 'Odtwórz podkład, $size. Najpierw zostanie pobrany',
              onTap: vm.download,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.download_outlined, size: 20, color: colors.accent),
                if (!compact) ...[const SizedBox(width: 6), Text('Podkład $size', style: _ui(context))],
              ]),
            );
          case BackingPhase.downloading:
            final percent = (vm.progress * 100).round();
            return Row(mainAxisSize: MainAxisSize.min, children: [
              _Tap(
                label: 'Pobieranie podkładu, $percent procent',
                liveRegion: percent % 10 == 0,
                onTap: _openSheet,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      value: vm.progress,
                      strokeWidth: 2,
                      color: colors.accent,
                      backgroundColor: colors.line,
                    ),
                  ),
                  if (!compact) ...[const SizedBox(width: 8), Text('$percent%', style: _ui(context))],
                ]),
              ),
              if (!compact)
                _Tap(label: 'Anuluj pobieranie', onTap: vm.cancelDownload, child: Text('Anuluj', style: _ui(context, weight: FontWeight.w600))),
            ]);
          case BackingPhase.ready:
            return Row(mainAxisSize: MainAxisSize.min, children: [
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
              if (!compact)
                _Tap(
                  label: 'Pozycja odtwarzania, ${_time(vm.position)} z ${_time(vm.duration)}. Otwórz odtwarzacz',
                  onTap: _openSheet,
                  child: Text(_time(vm.position), style: _ui(context, weight: FontWeight.w600)),
                ),
            ]);
        }
      },
    );
  }
}

/// A tap target of at least 48 x 48 with a semantic label.
class _Tap extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final Widget child;
  final bool liveRegion;

  const _Tap({required this.label, required this.onTap, required this.child, this.liveRegion = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      liveRegion: liveRegion,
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

/// Under the top row after a failed download or playback.
class BackingErrorBanner extends StatelessWidget {
  final BackingViewModel viewModel;

  const BackingErrorBanner({super.key, required this.viewModel});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListenableBuilder(
      listenable: viewModel,
      builder: (context, _) {
        final error = viewModel.error;
        if (error == null) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(SongTextScale.sideMargin, 4, 10, 4),
          child: Row(children: [
            Icon(Icons.error_outline, size: 20, color: colors.destructive),
            const SizedBox(width: 10),
            Expanded(
              child: Text(error, style: TextStyle(fontFamily: AppFonts.ui, fontSize: 14, height: 1.45, color: colors.textSecondary)),
            ),
            _Tap(label: 'Ponów', onTap: viewModel.retry, child: Text('Ponów', style: _ui(context, size: 14.5, weight: FontWeight.w600))),
          ]),
        );
      },
    );
  }
}

/// Not modal: the text above keeps scrolling, there is no scrim.
class BackingSheet extends StatelessWidget {
  final BackingViewModel viewModel;
  final VoidCallback onClose;

  const BackingSheet({super.key, required this.viewModel, required this.onClose});

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.56;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SingleChildScrollView(
        child: ListenableBuilder(
          listenable: viewModel,
          builder: (context, _) {
            final vm = viewModel;
            final asset = vm.asset;
            final Widget body;
            switch (vm.phase) {
              case BackingPhase.downloading:
                body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  LinearProgressIndicator(value: vm.progress, color: colors.accent, backgroundColor: colors.line),
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: Text('Pobieranie… ${(vm.progress * 100).round()}%', style: _ui(context, size: 15, color: colors.textSecondary))),
                    TextButton(style: quietButton, onPressed: vm.cancelDownload, child: Text('Anuluj', style: _ui(context, size: 15, weight: FontWeight.w600))),
                  ]),
                ]);
              case BackingPhase.ready when vm.error == null:
                final max = vm.duration.inMilliseconds.toDouble();
                final value = vm.position.inMilliseconds.toDouble().clamp(0, max <= 0 ? 1 : max).toDouble();
                body = Row(children: [
                  Semantics(
                    button: true,
                    label: vm.playing ? 'Wstrzymaj podkład' : 'Odtwórz podkład',
                    excludeSemantics: true,
                    onTap: vm.togglePlay,
                    child: GestureDetector(
            behavior: HitTestBehavior.opaque,
                      onTap: vm.togglePlay,
                      child: SizedBox(
                        width: 64,
                        height: 64,
                        child: Center(
                          child: Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: colors.accent, width: 1.5)),
                            child: Icon(vm.playing ? Icons.pause : Icons.play_arrow, size: 28, color: colors.accent),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Column(children: [
                      Semantics(
                        label: 'Pozycja odtwarzania',
                        value: '${_time(vm.position)} z ${_time(vm.duration)}',
                        child: SliderTheme(
                          data: SliderTheme.of(context).copyWith(
                            trackHeight: 3,
                            activeTrackColor: colors.accent,
                            inactiveTrackColor: colors.line,
                            thumbColor: colors.accent,
                            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 11),
                          ),
                          child: Slider(
                            value: value,
                            max: max <= 0 ? 1 : max,
                            onChanged: max <= 0 ? null : (v) => vm.seek(Duration(milliseconds: v.round())),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          Text(_time(vm.position), style: _ui(context, size: 13, color: colors.textSecondary)),
                          Text(_time(vm.duration), style: _ui(context, size: 13, color: colors.textTertiary)),
                        ]),
                      ),
                    ]),
                  ),
                ]);
              default:
                final failed = vm.error != null;
                body = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (failed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(vm.error!, style: TextStyle(fontFamily: AppFonts.ui, fontSize: 15, height: 1.45, color: colors.textSecondary)),
                    ),
                  OutlinedButton(
                    onPressed: failed ? vm.retry : vm.download,
                    style: OutlinedButton.styleFrom(
                      splashFactory: NoSplash.splashFactory,
                      enableFeedback: false,
                      overlayColor: Colors.transparent,
                      minimumSize: const Size(0, 52),
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      side: BorderSide(color: colors.accent),
                      shape: const StadiumBorder(),
                    ),
                    child: Text(
                      failed ? 'Spróbuj ponownie' : 'Pobierz podkład${asset == null ? '' : ' ${_megabytes(asset.size)}'}',
                      style: _ui(context, size: 15, weight: FontWeight.w600),
                    ),
                  ),
                ]);
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(SongTextScale.sideMargin, 8, SongTextScale.sideMargin, 8),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Center(child: Container(width: 34, height: 3, decoration: BoxDecoration(color: colors.indexDots, borderRadius: BorderRadius.circular(2)))),
                const SizedBox(height: 14),
                Text('PODKŁAD', style: _ui(context, size: 10.5, color: colors.textSecondary).copyWith(letterSpacing: 10.5 * 0.24)),
                const SizedBox(height: 8),
                body,
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(style: quietButton, onPressed: onClose, child: Text('Zamknij', style: _ui(context, size: 15, weight: FontWeight.w600))),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}
