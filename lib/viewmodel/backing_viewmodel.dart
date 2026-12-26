import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:spiewnik/data/audio_playback.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/manifest.dart';

enum BackingPhase { checking, remote, downloading, ready }

/// State of the backing track of one song: not downloaded, downloading, ready to play. One per song page;
/// disposing it stops the sound.
class BackingViewModel extends ChangeNotifier {
  final RemoteContent remote;
  final int number;

  BackingPhase phase = BackingPhase.checking;
  double progress = 0;

  /// Set after a failed download or playback; the UI shows a banner with „Ponów”.
  String? error;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  bool playing = false;

  DownloadToken? _token;
  AudioPlayback? _player;
  bool _loaded = false;
  bool _disposed = false;
  final List<StreamSubscription<Object?>> _subs = [];

  BackingViewModel({required this.remote, required this.number}) {
    _check();
  }

  String get _id => Manifest.idFor(number);
  Asset? get asset => remote.manifest.value.audio[_id];

  /// Fraction for the progress line: the download, or the playback position.
  double get fraction {
    if (phase == BackingPhase.downloading) {
      return progress;
    }
    final total = duration.inMilliseconds;
    return phase == BackingPhase.ready && total > 0 ? (position.inMilliseconds / total).clamp(0.0, 1.0) : 0;
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _check() async {
    final a = asset;
    final file = a == null ? null : await remote.cache.cached(a);
    if (_disposed) {
      return;
    }
    phase = file == null ? BackingPhase.remote : BackingPhase.ready;
    _notify();
    if (file != null) {
      await _load();
    }
  }

  /// Downloads the track and starts playing it.
  Future<void> download() async {
    final a = asset;
    final url = remote.manifest.value.audioUrl(_id);
    if (a == null || url == null || phase == BackingPhase.downloading) {
      return;
    }
    phase = BackingPhase.downloading;
    progress = 0;
    error = null;
    _notify();
    final token = _token = DownloadToken();
    try {
      await remote.cache.download(url, a, token: token, onProgress: (p) {
        progress = p;
        _notify();
      });
    } on DownloadException catch (e) {
      phase = BackingPhase.remote;
      error = e.cancelled ? null : 'Nie udało się pobrać podkładu. Sprawdź połączenie z internetem.';
      _notify();
      return;
    }
    if (_disposed) {
      return;
    }
    phase = BackingPhase.ready;
    _notify();
    if (await _load()) {
      await _player?.play();
    }
  }

  void cancelDownload() => _token?.cancel();

  Future<bool> _load() async {
    final a = asset;
    if (a == null) {
      return false;
    }
    if (_loaded) {
      return true;
    }
    try {
      final player = _player ??= remote.createPlayer();
      _subs
        ..add(player.position.listen((p) {
          position = p;
          _notify();
        }))
        ..add(player.playing.listen((p) {
          playing = p;
          _notify();
        }))
        ..add(player.completed.listen((done) async {
          if (done) {
            await player.pause();
            await player.seek(Duration.zero);
          }
        }));
      duration = await player.setFile(remote.cache.fileFor(a).path) ?? Duration.zero;
      _loaded = true;
      _notify();
      return true;
    } catch (e) {
      remote.logger.w('Audio playback failed: $e');
      error = 'Nie udało się odtworzyć podkładu.';
      _notify();
      return false;
    }
  }

  Future<void> togglePlay() async {
    if (phase != BackingPhase.ready || !await _load()) {
      return;
    }
    await (playing ? _player?.pause() : _player?.play());
  }

  Future<void> seek(Duration to) async {
    position = to; // at once, so the thumb does not jump back before the player reports it
    _notify();
    await _player?.seek(to);
  }

  /// „Ponów”: tries again whatever failed.
  Future<void> retry() async {
    error = null;
    _notify();
    if (phase == BackingPhase.ready) {
      await _load();
    } else {
      await download();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _token?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }
}
