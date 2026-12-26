import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:spiewnik/data/audio_playback.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/manifest_repository.dart';
import 'package:spiewnik/model/manifest.dart';

/// Remote files of the songbook (scores, audio): the manifest plus the on-disk cache.
class RemoteContent {
  final ManifestRepository manifestRepository;
  final FileCacheService cache;
  final Logger logger;

  /// Makes one player per song screen; replaced by a fake in tests.
  final AudioPlayback Function() createPlayer;

  RemoteContent({
    required this.manifestRepository,
    required this.cache,
    required this.logger,
    this.createPlayer = JustAudioPlayback.new,
  });

  ValueListenable<Manifest> get manifest => manifestRepository.manifest;

  /// SVG source of the score of song [number], or null when there is none or it cannot be had. [narrow] asks for the
  /// phone layout. Small files, fetched on first use. When the version from the manifest cannot be fetched, the copy
  /// under the same name is better than none. Never throws.
  Future<String?> score(int number, {required bool narrow}) async {
    final id = Manifest.idFor(number);
    final m = manifest.value;
    final asset = m.score(id, narrow: narrow);
    final url = m.urlOf(asset);
    if (asset == null || url == null) {
      return null;
    }
    try {
      final file = await cache.cached(asset) ?? await cache.download(url, asset);
      return await file.readAsString();
    } catch (e) {
      logger.i('Score of $id not downloaded: $e');
      try {
        final stale = cache.fileFor(asset);
        return await stale.exists() ? await stale.readAsString() : null;
      } catch (_) {
        return null;
      }
    }
  }
}
