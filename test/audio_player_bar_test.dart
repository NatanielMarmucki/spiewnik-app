import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:spiewnik/data/audio_playback.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/manifest_repository.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/manifest.dart';
import 'package:spiewnik/view/audio_player_bar.dart';

class _FakePlayer implements AudioPlayback {
  final calls = <String>[];
  final _playing = StreamController<bool>.broadcast();

  @override
  Future<Duration?> setFile(String path) async => const Duration(seconds: 90);
  @override
  Future<void> play() async {
    calls.add('play');
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _playing.add(false);
  }

  @override
  Future<void> seek(Duration position) async => calls.add('seek');
  @override
  Stream<Duration> get position => const Stream.empty();
  @override
  Stream<bool> get playing => _playing.stream;
  @override
  Stream<bool> get completed => const Stream.empty();
  @override
  Future<void> dispose() async => _playing.close();
}

void main() {
  late Directory tmp;
  late _FakePlayer player;
  late RemoteContent remote;

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('audio_bar');
    player = _FakePlayer();
    final repo = ManifestRepository(storage: File('${tmp.path}/m.json'), logger: Logger(level: Level.off));
    repo.manifest.value = Manifest.fromJson({
      'baseUrl': 'http://127.0.0.1:1/',
      'audio': {'0014': {'file': 'audio/0014-v1.mp3', 'size': 2804505}},
    });
    remote = RemoteContent(
      manifestRepository: repo,
      cache: FileCacheService(Directory('${tmp.path}/remote')),
      logger: Logger(level: Level.off),
      createPlayer: () => player,
    );
  });

  tearDown(() => tmp.deleteSync(recursive: true));

  /// Real file and socket IO completes outside fake time: alternate between real waiting and pumping.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: AudioPlayerBar(number: 14, remote: remote))));
    await settle(tester);
  }

  testWidgets('not downloaded: offers the download with its size; offline gives a message', (tester) async {
    await pump(tester);
    expect(find.text('Odtwórz podkład (2,8 MB)'), findsOneWidget);
    await tester.tap(find.text('Odtwórz podkład (2,8 MB)'));
    await settle(tester);
    expect(find.textContaining('Nie udało się pobrać podkładu'), findsOneWidget);
    expect(player.calls, isEmpty);
  });

  testWidgets('downloaded: plays and pauses', (tester) async {
    final file = File('${tmp.path}/remote/audio/0014-v1.mp3')..createSync(recursive: true);
    file.writeAsBytesSync(List.filled(2804505, 0));
    await pump(tester);
    await tester.tap(find.byTooltip('Odtwórz podkład'));
    await settle(tester);
    expect(player.calls, ['play']);
    expect(find.text('0:00 / 1:30'), findsOneWidget);
    await tester.tap(find.byTooltip('Pauza'));
    await settle(tester);
    expect(player.calls, ['play', 'pause']);
  });
}
