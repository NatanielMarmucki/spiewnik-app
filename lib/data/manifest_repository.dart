import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:logger/logger.dart';
import 'package:spiewnik/model/manifest.dart';

/// The manifest of remote files: the copy from the last successful fetch is used at once, a fresh one is
/// fetched in the background (5 s timeout). Without network and without a copy it is [Manifest.empty], and
/// the app simply has no audio and score buttons. Never throws.
class ManifestRepository {
  /// `--dart-define=MANIFEST_URL=http://127.0.0.1:8765/manifest.json` tries out files before they are on the CDN.
  static final Uri defaultUrl =
      Uri.parse(const String.fromEnvironment('MANIFEST_URL', defaultValue: 'https://cdn.marmucki.dev/manifest.json'));

  final File storage;
  final Uri url;
  final Logger logger;
  final Duration timeout;

  final ValueNotifier<Manifest> manifest = ValueNotifier(Manifest.empty);

  ManifestRepository({required this.storage, required this.logger, Uri? url, this.timeout = const Duration(seconds: 5)})
      : url = url ?? defaultUrl;

  /// Reads the stored copy, then starts a refresh without waiting for it.
  Future<void> start() async {
    try {
      if (await storage.exists()) {
        manifest.value = Manifest.fromJson(jsonDecode(await storage.readAsString()));
      }
    } catch (e) {
      logger.w('Stored manifest unreadable, ignoring it.', error: e);
    }
    unawaited(refresh());
  }

  Future<void> refresh() async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      final request = await client.getUrl(url).timeout(timeout);
      final response = await request.close().timeout(timeout);
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      final text = await response.transform(utf8.decoder).join().timeout(timeout);
      final json = jsonDecode(text);
      // A page that is not a manifest (a captive portal, an error) must not replace a good copy.
      if (json is! Map || json['baseUrl'] is! String) {
        throw const FormatException('not a manifest');
      }
      manifest.value = Manifest.fromJson(json);
      await storage.parent.create(recursive: true);
      await storage.writeAsString(text);
    } catch (e) {
      logger.i('Manifest not refreshed, keeping the stored one: $e');
    } finally {
      client.close(force: true);
    }
  }
}
