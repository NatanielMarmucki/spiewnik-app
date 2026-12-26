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
  final positions = StreamController<Duration>.broadcast();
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
  Future<void> seek(Duration position) async => calls.add('seek ${position.inSeconds}');
  @override
  Stream<Duration> get position => positions.stream;
  @override
  Stream<bool> get playing => _playing.stream;
  @override
  Stream<bool> get completed => const Stream.empty();
  @override
  Future<void> dispose() async {
    await positions.close();
    await _playing.close();
  }
}

/// Song 7 has a score, 14 has audio (2 804 505 bytes) and a score, 8 has nothing. [svg] null = the score fails.
class FakeRemote extends RemoteContent {
  final String? svg;

  /// The layouts asked for, in order.
  final List<bool> narrowAsked = [];
  final FakePlayer player;

  factory FakeRemote({String? svg, required Directory dir}) => FakeRemote._(svg, dir, FakePlayer());

  FakeRemote._(this.svg, Directory dir, this.player)
      : super(
          manifestRepository: ManifestRepository(storage: File('${dir.path}/m.json'), logger: Logger(level: Level.off)),
          cache: FileCacheService(Directory('${dir.path}/remote')),
          logger: Logger(level: Level.off),
          createPlayer: () => player,
        ) {
    manifestRepository.manifest.value = Manifest.fromJson({
      // Nothing listens here, so downloads fail fast.
      'baseUrl': 'http://127.0.0.1:1/',
      'scores': {
        '0007': {'file': 'scores/0007-v1.svg', 'size': 1},
        '0014': {'file': 'scores/0014-v1.svg', 'size': 1},
      },
      'audio': {'0014': {'file': 'audio/0014-v1.mp3', 'size': 2804505}},
    });
  }

  @override
  Future<String?> score(int number, {required bool narrow}) async {
    narrowAsked.add(narrow);
    return svg;
  }
}
