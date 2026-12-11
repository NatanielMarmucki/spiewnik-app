import 'dart:async';

import 'package:flutter/material.dart';
import 'package:spiewnik/data/audio_playback.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/manifest.dart';
import 'package:spiewnik/theme/song_text_scale.dart';

/// Backing track of one song: „Odtwórz podkład (2,8 MB)”, then download progress, then a player.
/// The page is gone when the song is turned away from, and so is the player.
class AudioPlayerBar extends StatefulWidget {
  final int number;
  final RemoteContent remote;

  const AudioPlayerBar({super.key, required this.number, required this.remote});

  @override
  State<AudioPlayerBar> createState() => _AudioPlayerBarState();
}

enum _Phase { checking, remote, downloading, ready }

class _AudioPlayerBarState extends State<AudioPlayerBar> {
  _Phase _phase = _Phase.checking;
  double _progress = 0;
  String? _error;
  DownloadToken? _token;
  AudioPlayback? _player;
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _playing = false;
  bool _loaded = false;
  final List<StreamSubscription<Object?>> _subs = [];

  String get _id => Manifest.idFor(widget.number);
  Asset? get _asset => widget.remote.manifest.value.audio[_id];

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final asset = _asset;
    final file = asset == null ? null : await widget.remote.cache.cached(asset);
    if (mounted) {
      setState(() => _phase = file == null ? _Phase.remote : _Phase.ready);
    }
  }

  @override
  void dispose() {
    _token?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final asset = _asset;
    final url = widget.remote.manifest.value.audioUrl(_id);
    if (asset == null || url == null) {
      return;
    }
    setState(() {
      _phase = _Phase.downloading;
      _progress = 0;
      _error = null;
    });
    final token = _token = DownloadToken();
    try {
      await widget.remote.cache.download(
        url,
        asset,
        token: token,
        onProgress: (p) => mounted ? setState(() => _progress = p) : null,
      );
    } on DownloadException catch (e) {
      if (mounted) {
        setState(() {
          _phase = _Phase.remote;
          _error = e.cancelled ? null : 'Nie udało się pobrać podkładu. Sprawdź połączenie z internetem.';
        });
      }
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() => _phase = _Phase.ready);
    await _play();
  }

  Future<void> _play() async {
    final asset = _asset;
    if (asset == null) {
      return;
    }
    try {
      final player = _player ??= widget.remote.createPlayer();
      if (!_loaded) {
        _subs
          ..add(player.position.listen((p) => mounted ? setState(() => _position = p) : null))
          ..add(player.playing.listen((p) => mounted ? setState(() => _playing = p) : null))
          ..add(player.completed.listen((done) async {
            if (done) {
              await player.pause();
              await player.seek(Duration.zero);
            }
          }));
        _duration = await player.setFile(widget.remote.cache.fileFor(asset).path) ?? Duration.zero;
        _loaded = true;
      }
      await player.play();
    } catch (e) {
      widget.remote.logger.w('Audio playback failed: $e');
      if (mounted) {
        setState(() => _error = 'Nie udało się odtworzyć podkładu.');
      }
    }
  }

  static String _time(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final asset = _asset;
    final Widget body;
    switch (_phase) {
      case _Phase.checking:
        body = const SizedBox.shrink();
      case _Phase.remote:
        final mb = asset == null ? '' : ' (${(asset.size / 1000000).toStringAsFixed(1).replaceAll('.', ',')} MB)';
        body = Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _start,
            icon: const Icon(Icons.play_circle_outline),
            label: Text('Odtwórz podkład$mb'),
          ),
        );
      case _Phase.downloading:
        body = Row(
          children: [
            Expanded(child: LinearProgressIndicator(value: _progress)),
            TextButton(onPressed: () => _token?.cancel(), child: const Text('Anuluj')),
          ],
        );
      case _Phase.ready:
        final max = _duration.inMilliseconds.toDouble();
        body = Row(
          children: [
            IconButton(
              tooltip: _playing ? 'Pauza' : 'Odtwórz podkład',
              onPressed: () => _playing ? _player?.pause() : _play(),
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
            ),
            Expanded(
              child: Slider(
                value: _position.inMilliseconds.clamp(0, max <= 0 ? 1 : max.toInt()).toDouble(),
                max: max <= 0 ? 1 : max,
                onChanged: max <= 0 ? null : (v) => _player?.seek(Duration(milliseconds: v.round())),
              ),
            ),
            Text('${_time(_position)} / ${_time(_duration)}', style: style),
          ],
        );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: SongTextScale.sideMargin),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          body,
          if (_error != null) Text(_error!, style: style?.copyWith(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    );
  }
}
