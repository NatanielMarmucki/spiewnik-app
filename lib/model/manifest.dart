/// Manifest of the remote files (audio backing tracks, scores) on the CDN. Its `chords` section is for app 12.2 and older.
class Asset {
  final String file;
  final int size;

  const Asset({required this.file, required this.size});
}

class Manifest {
  final int version;
  final String baseUrl;
  final Map<String, Asset> audio;

  /// Scores (SVG) laid out for a tablet or a phone held sideways.
  final Map<String, Asset> scores;

  /// The same scores with about two bars in a line, for a narrow screen.
  final Map<String, Asset> scoresPhone;

  const Manifest({
    this.version = 0,
    this.baseUrl = '',
    this.audio = const {},
    this.scores = const {},
    this.scoresPhone = const {},
  });

  static const Manifest empty = Manifest();

  /// `1` -> `0001`. Songs 1604 and 1762 are plain numbers, not special cases.
  static String idFor(int number) => number.toString().padLeft(4, '0');

  /// Tolerant: unknown keys are ignored, a missing or malformed section is empty, a malformed entry is skipped.
  /// Never throws; a manifest that is not a JSON object is [empty].
  factory Manifest.fromJson(Object? json) {
    if (json is! Map) {
      return empty;
    }
    Map<String, Asset> section(Object? raw) {
      final result = <String, Asset>{};
      if (raw is Map) {
        raw.forEach((key, value) {
          if (key is String && value is Map && value['file'] is String && value['size'] is int) {
            result[key] = Asset(file: value['file'] as String, size: value['size'] as int);
          }
        });
      }
      return result;
    }

    return Manifest(
      version: json['version'] is int ? json['version'] as int : 0,
      baseUrl: json['baseUrl'] is String ? json['baseUrl'] as String : '',
      audio: section(json['audio']),
      scores: section(json['scores']),
      scoresPhone: section(json['scoresPhone']),
    );
  }

  bool hasAudio(String id) => audio.containsKey(id);
  bool hasScore(String id) => scores.containsKey(id);

  String? audioUrl(String id) => urlOf(audio[id]);

  /// The score to show; a [narrow] screen gets the phone layout when there is one.
  Asset? score(String id, {required bool narrow}) => (narrow ? scoresPhone[id] : null) ?? scores[id];

  String? urlOf(Asset? asset) => asset == null || baseUrl.isEmpty ? null : '$baseUrl${asset.file}';
}
