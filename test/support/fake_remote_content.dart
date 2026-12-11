import 'dart:async';
import 'dart:io';

import 'package:logger/logger.dart';
import 'package:spiewnik/data/audio_playback.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/manifest_repository.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/manifest.dart';

class FakePlayer implements AudioPlayback {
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

/// Song 7 has chords, 14 has audio (2 804 505 bytes) and chords, 8 has nothing. [chordsText] null = chords fail.
class FakeRemote extends RemoteContent {
  final String? chordsText;
  final FakePlayer player;

  factory FakeRemote({String? chordsText, required Directory dir}) => FakeRemote._(chordsText, dir, FakePlayer());

  FakeRemote._(this.chordsText, Directory dir, this.player)
      : super(
          manifestRepository: ManifestRepository(storage: File('${dir.path}/m.json'), logger: Logger(level: Level.off)),
          cache: FileCacheService(Directory('${dir.path}/remote')),
          logger: Logger(level: Level.off),
          createPlayer: () => player,
        ) {
    manifestRepository.manifest.value = Manifest.fromJson({
      // Nothing listens here, so downloads fail fast.
      'baseUrl': 'http://127.0.0.1:1/',
      'chords': {
        '0007': {'file': 'chords/0007.cho', 'size': 1},
        '0014': {'file': 'chords/0014.cho', 'size': 1},
      },
      'audio': {'0014': {'file': 'audio/0014-v1.mp3', 'size': 2804505}},
    });
  }

  @override
  Future<String?> chords(int number) async => chordsText;
}
