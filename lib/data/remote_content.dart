import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:spiewnik/data/audio_playback.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/manifest_repository.dart';
import 'package:spiewnik/model/manifest.dart';

/// Remote files of the songbook (chords, audio): the manifest plus the on-disk cache.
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

  /// ChordPro source of song [number], or null when there are no chords or they cannot be had.
  /// Small files: fetched on first use and again when the size in the manifest changes. A stale copy is
  /// better than none, so a failed refresh falls back to it. Never throws.
  Future<String?> chords(int number) async {
    final id = Manifest.idFor(number);
    final m = manifest.value;
    final asset = m.chords[id];
    final url = m.chordsUrl(id);
    if (asset == null || url == null) {
      return null;
    }
    try {
      final file = await cache.cached(asset) ?? await cache.download(url, asset);
      return await file.readAsString();
    } catch (e) {
      logger.i('Chords of $id not downloaded: $e');
      try {
        final stale = cache.fileFor(asset);
        return await stale.exists() ? await stale.readAsString() : null;
      } catch (_) {
        return null;
      }
    }
  }
}
