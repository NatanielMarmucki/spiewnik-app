import 'package:just_audio/just_audio.dart';

/// What the app needs from an audio player; [JustAudioPlayback] is the real one.
abstract class AudioPlayback {
  /// Loads a file; returns its duration when known.
  Future<Duration?> setFile(String path);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Stream<Duration> get position;
  Stream<bool> get playing;
  Stream<bool> get completed;
  Future<void> dispose();
}

class JustAudioPlayback implements AudioPlayback {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<Duration?> setFile(String path) => _player.setFilePath(path);

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Stream<Duration> get position => _player.positionStream;

  @override
  Stream<bool> get playing => _player.playingStream;

  @override
  Stream<bool> get completed => _player.processingStateStream.map((s) => s == ProcessingState.completed);

  @override
  Future<void> dispose() => _player.dispose();
}
