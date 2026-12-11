/// Manifest of the remote files (audio backing tracks, chords); see docs/ for the layout on the CDN.
class Asset {
  final String file;
  final int size;

  const Asset({required this.file, required this.size});
}

class Manifest {
  final int version;
  final String baseUrl;
  final Map<String, Asset> audio;
  final Map<String, Asset> chords;

  const Manifest({this.version = 0, this.baseUrl = '', this.audio = const {}, this.chords = const {}});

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
      chords: section(json['chords']),
    );
  }

  bool hasAudio(String id) => audio.containsKey(id);
  bool hasChords(String id) => chords.containsKey(id);

  String? audioUrl(String id) => _url(audio[id]);
  String? chordsUrl(String id) => _url(chords[id]);

  String? _url(Asset? asset) => asset == null || baseUrl.isEmpty ? null : '$baseUrl${asset.file}';
}
