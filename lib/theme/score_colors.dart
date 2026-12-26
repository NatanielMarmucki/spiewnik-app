import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:spiewnik/theme/app_colors.dart';

/// The score files are drawn in the four colors of the light theme; this maps each of them to the same role
/// in the current theme.
class ScoreColorMapper extends ColorMapper {
  final Color ink;
  final Color accent;
  final Color staff;
  final Color minor;

  const ScoreColorMapper({required this.ink, required this.accent, required this.staff, required this.minor});

  factory ScoreColorMapper.of(BuildContext context) {
    final colors = context.appColors;
    final scheme = Theme.of(context).colorScheme;
    return ScoreColorMapper(
      ink: scheme.onSurface,
      accent: colors.accent,
      staff: scheme.brightness == Brightness.dark ? const Color(0xFF6E7076) : const Color(0xFF8C877E),
      minor: colors.textTertiary,
    );
  }

  @override
  Color substitute(String? id, String elementName, String attributeName, Color color) => switch (color.toARGB32()) {
        0xFF1B1A17 => ink, // notes, clefs, words
        0xFF7A5518 => accent, // chord symbols, repeats, verse numbers
        0xFF8C877E => staff,
        0xFF6E6A62 => minor, // bar numbers, voltas
        _ => color,
      };

  // Compared by flutter_svg to decide whether the picture has to be read again.
  @override
  bool operator ==(Object other) =>
      other is ScoreColorMapper &&
      other.ink == ink &&
      other.accent == accent &&
      other.staff == staff &&
      other.minor == minor;

  @override
  int get hashCode => Object.hash(ink, accent, staff, minor);
}
