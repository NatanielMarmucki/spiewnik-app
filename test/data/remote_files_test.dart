import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/manifest_repository.dart';
import 'package:spiewnik/model/manifest.dart';

void main() {
  late Directory tmp;
  late HttpServer server;
  late Map<String, Uint8List> files;
  var hits = 0;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('remote_files');
    files = {};
    hits = 0;
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((req) async {
      hits++;
      final body = files[req.uri.path];
      if (body == null) {
        req.response.statusCode = 404;
      } else {
        req.response.add(body);
      }
      await req.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await tmp.delete(recursive: true);
  });

  String url(String path) => 'http://127.0.0.1:${server.port}$path';
  Uint8List bytes(int n) => Uint8List.fromList(List.filled(n, 7));

  group('ManifestRepository', () {
    ManifestRepository repo({Uri? at}) => ManifestRepository(
          storage: File('${tmp.path}/manifest.json'),
          logger: Logger(level: Level.off),
          url: at ?? Uri.parse(url('/manifest.json')),
          timeout: const Duration(seconds: 1),
        );

    test('fetches, stores and then works offline from the stored copy', () async {
      files['/manifest.json'] = Uint8List.fromList('{"baseUrl":"b/","audio":{"0001":{"file":"a.mp3","size":3}}}'.codeUnits);
      final online = repo();
      await online.refresh();
      expect(online.manifest.value.hasAudio('0001'), isTrue);

      final offline = repo(at: Uri.parse('http://127.0.0.1:1/x'));
      await offline.start();
      expect(offline.manifest.value.hasAudio('0001'), isTrue);
    });

    test('no network and no copy is an empty manifest; garbage does not replace a good copy', () async {
      final none = repo(at: Uri.parse('http://127.0.0.1:1/x'));
      await none.refresh();
      expect(none.manifest.value.audio, isEmpty);

      files['/manifest.json'] = Uint8List.fromList('{"baseUrl":"b/","chords":{"0002":{"file":"c.cho","size":1}}}'.codeUnits);
      final r = repo();
      await r.refresh();
      files['/manifest.json'] = Uint8List.fromList('<html>login</html>'.codeUnits);
      await r.refresh();
      expect(r.manifest.value.hasChords('0002'), isTrue);
    });
  });

  group('FileCacheService', () {
    test('downloads once, reports progress, replaces older versions', () async {
      final cache = FileCacheService(Directory('${tmp.path}/cache'));
      files['/audio/0014-v1.mp3'] = bytes(100);
      files['/audio/0014-v2.mp3'] = bytes(120);
      const v1 = Asset(file: 'audio/0014-v1.mp3', size: 100);
      const v2 = Asset(file: 'audio/0014-v2.mp3', size: 120);

      final progress = <double>[];
      await cache.download(url('/audio/0014-v1.mp3'), v1, onProgress: progress.add);
      expect(progress.last, 1.0);
      final before = hits;
      await cache.download(url('/audio/0014-v1.mp3'), v1);
      expect(hits, before, reason: 'already stored, no second download');

      await cache.download(url('/audio/0014-v2.mp3'), v2);
      expect(await cache.cached(v1), isNull);
      expect(await cache.cached(v2), isNotNull);
      expect(await cache.sizeOf('audio'), 120);
      await cache.clear('audio');
      expect(await cache.sizeOf('audio'), 0);
    });

    test('wrong size and 404 fail cleanly, leaving no file', () async {
      final cache = FileCacheService(Directory('${tmp.path}/cache'));
      files['/audio/0001-v1.mp3'] = bytes(10);
      const wrong = Asset(file: 'audio/0001-v1.mp3', size: 99);
      await expectLater(cache.download(url('/audio/0001-v1.mp3'), wrong), throwsA(isA<DownloadException>()));
      expect(await cache.cached(wrong), isNull);
      const missing = Asset(file: 'audio/0002-v1.mp3', size: 1);
      await expectLater(cache.download(url('/audio/0002-v1.mp3'), missing), throwsA(isA<DownloadException>()));
      await expectLater(
        cache.download('http://127.0.0.1:1/x', missing),
        throwsA(isA<DownloadException>()),
      );
      expect(await cache.sizeOf('audio'), 0);
    });

    test('a changed size of a chords file downloads it again under the same name', () async {
      final cache = FileCacheService(Directory('${tmp.path}/cache'));
      files['/chords/0001.cho'] = bytes(5);
      await cache.download(url('/chords/0001.cho'), const Asset(file: 'chords/0001.cho', size: 5));
      files['/chords/0001.cho'] = bytes(8);
      final f = await cache.download(url('/chords/0001.cho'), const Asset(file: 'chords/0001.cho', size: 8));
      expect(await f.length(), 8);
    });
  });
}
