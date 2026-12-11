import 'package:flutter/material.dart';
import 'package:spiewnik/theme/app_colors.dart';
import 'package:spiewnik/theme/app_text_theme.dart';
import 'package:spiewnik/theme/song_text_scale.dart';

/// Strip above the bottom bar in the chords view: tone (transposition) on the left, text size on the right.
/// Everything that changes while singing is here, within reach of the thumb.
class ChordsDock extends StatelessWidget {
  final int transpose;
  final ValueChanged<int> onTranspose;
  final VoidCallback onReset;
  final VoidCallback onSmaller;
  final VoidCallback onLarger;

  const ChordsDock({
    super.key,
    required this.transpose,
    required this.onTranspose,
    required this.onReset,
    required this.onSmaller,
    required this.onLarger,
  });

  static String valueLabel(int t) => t > 0 ? '+$t' : (t < 0 ? '−${-t}' : '0');

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final compact = isCompactTextScale(context);
    TextStyle ui(double size, FontWeight w, Color c) =>
        TextStyle(fontFamily: AppFonts.ui, fontSize: size, fontWeight: w, height: 1.1, color: c, fontFeatures: tabularFigures);

    Widget button({required String label, required VoidCallback onTap, required Widget child}) => Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: onTap,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: SizedBox(width: 52, height: 52, child: Center(child: child)),
          ),
        );

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        border: Border(top: BorderSide(color: colors.line)),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              if (!compact)
                Padding(
                  padding: const EdgeInsets.only(left: 12, right: 2),
                  child: Text('TON', style: ui(10.5, FontWeight.w500, colors.textSecondary).copyWith(letterSpacing: 10.5 * 0.2)),
                ),
              button(label: 'Obniż o półton', onTap: () => onTranspose(-1), child: Icon(Icons.remove, size: 20, color: colors.textTertiary)),
              Semantics(
                button: true,
                label: 'Ton ${valueLabel(transpose)}. Dotknij, aby wyzerować',
                excludeSemantics: true,
                onTap: onReset,
                child: GestureDetector(
            behavior: HitTestBehavior.opaque,
                  onTap: onReset,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 48, minHeight: 52),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(valueLabel(transpose), style: ui(17, FontWeight.w600, colors.accent)),
                        if (!compact) Text(transpose == 0 ? 'ton' : 'zeruj', style: ui(10.5, FontWeight.w400, colors.textSecondary)),
                      ],
                    ),
                  ),
                ),
              ),
              button(label: 'Podnieś o półton', onTap: () => onTranspose(1), child: Icon(Icons.add, size: 20, color: colors.textTertiary)),
              const Spacer(),
              button(label: 'Zmniejsz tekst', onTap: onSmaller, child: Text('A−', style: ui(15, FontWeight.w600, colors.textSecondary))),
              button(label: 'Zwiększ tekst', onTap: onLarger, child: Text('A+', style: ui(15, FontWeight.w600, colors.textSecondary))),
            ],
          ),
        ),
      ),
    );
  }
}
