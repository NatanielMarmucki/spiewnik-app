import 'dart:async';
import 'dart:io';

import 'package:spiewnik/model/manifest.dart';

/// Cancels one running [FileCacheService.download].
class DownloadToken {
  bool cancelled = false;
  HttpClient? _client;

  void cancel() {
    cancelled = true;
    _client?.close(force: true);
  }
}

class DownloadException implements Exception {
  final String message;
  final bool cancelled;

  const DownloadException(this.message, {this.cancelled = false});

  @override
  String toString() => 'DownloadException: $message';
}

/// Downloaded files, stored under the name from the manifest (which carries the version, `audio/0014-v2.mp3`).
class FileCacheService {
  final Directory root;

  FileCacheService(this.root);

  File fileFor(Asset asset) => File('${root.path}/${asset.file}');

  /// The stored file, only when it has the size the manifest promises (a half-written or outdated one does not count).
  Future<File?> cached(Asset asset) async {
    final file = fileFor(asset);
    try {
      return await file.exists() && await file.length() == asset.size ? file : null;
    } on FileSystemException {
      return null;
    }
  }

  /// Downloads [asset] from [url] unless it is already stored. Writes to `.part` first, so a broken download never
  /// looks like a finished file. Older versions of the same file are removed afterwards. Throws [DownloadException].
  Future<File> download(
    String url,
    Asset asset, {
    void Function(double progress)? onProgress,
    DownloadToken? token,
  }) async {
    final existing = await cached(asset);
    if (existing != null) {
      return existing;
    }
    final target = fileFor(asset);
    final part = File('${target.path}.part');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    token?._client = client;
    try {
      await target.parent.create(recursive: true);
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close();
      if (response.statusCode != 200) {
        throw DownloadException('HTTP ${response.statusCode}');
      }
      final sink = part.openWrite();
      var received = 0;
      try {
        await for (final chunk in response.timeout(const Duration(seconds: 30))) {
          sink.add(chunk);
          received += chunk.length;
          if (asset.size > 0) {
            onProgress?.call((received / asset.size).clamp(0.0, 1.0));
          }
        }
      } finally {
        await sink.close();
      }
      if (received != asset.size) {
        throw DownloadException('size $received, expected ${asset.size}');
      }
      await part.rename(target.path);
      await _removeOlderVersions(target);
      return target;
    } catch (e) {
      if (await part.exists()) {
        await part.delete();
      }
      if (token?.cancelled ?? false) {
        throw const DownloadException('cancelled', cancelled: true);
      }
      throw e is DownloadException ? e : DownloadException('$e');
    } finally {
      client.close(force: true);
    }
  }

  /// `0014-v1.mp3` goes when `0014-v2.mp3` arrives.
  Future<void> _removeOlderVersions(File current) async {
    final name = current.uri.pathSegments.last;
    final stem = RegExp(r'^(.*?)(?:-v\d+)?(\.[^.]+)$').firstMatch(name);
    if (stem == null) {
      return;
    }
    final sameFile = RegExp('^${RegExp.escape(stem[1]!)}(-v\\d+)?${RegExp.escape(stem[2]!)}\$');
    await for (final entity in current.parent.list()) {
      final other = entity.uri.pathSegments.last;
      if (entity is File && entity.path != current.path && sameFile.hasMatch(other)) {
        await entity.delete();
      }
    }
  }

  /// Bytes of everything stored in the [folder] (`audio`).
  Future<int> sizeOf(String folder) async {
    final dir = Directory('${root.path}/$folder');
    if (!await dir.exists()) {
      return 0;
    }
    var total = 0;
    await for (final entity in dir.list()) {
      if (entity is File) {
        total += await entity.length();
      }
    }
    return total;
  }

  Future<void> clear(String folder) async {
    final dir = Directory('${root.path}/$folder');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}
