import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logger/logger.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spiewnik/data/file_cache_service.dart';
import 'package:spiewnik/data/manifest_repository.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/font_size_model.dart';
import 'package:spiewnik/model/manifest.dart';
import 'package:spiewnik/theme/theme.dart';
import 'package:spiewnik/view/chords_content.dart';

class _FakeRemote extends RemoteContent {
  final String? text;

  _FakeRemote(this.text)
      : super(
          manifestRepository: ManifestRepository(storage: File('unused'), logger: Logger(level: Level.off)),
          cache: FileCacheService(Directory('unused')),
          logger: Logger(level: Level.off),
        ) {
    manifestRepository.manifest.value = Manifest.fromJson({
      'baseUrl': 'x/',
      'chords': {'0007': {'file': 'chords/0007.cho', 'size': 1}},
    });
  }

  @override
  Future<String?> chords(int number) async => text;
}

void main() {
  Widget host(Widget child) => ChangeNotifierProvider(
        create: (_) => FontSizeModel(),
        child: MaterialApp(theme: lightTheme, home: Scaffold(body: child)),
      );

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows chords, transposes, remembers per song, resets', (tester) async {
    await tester.pumpWidget(host(ChordsContent(number: 7, remote: _FakeRemote('{title: T}\n[a]Gdy [G]sam'))));
    await tester.pumpAndSettle();
    expect(find.text('a'), findsOneWidget);
    expect(find.text('Gdy'), findsOneWidget);

    await tester.tap(find.byTooltip('Tonacja +'));
    await tester.pumpAndSettle();
    expect(find.text('b'), findsOneWidget);
    expect(find.text('Gis'), findsOneWidget);
    expect((await SharedPreferences.getInstance()).getInt('chordTranspose.0007'), 1);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('a'), findsOneWidget);
  });

  testWidgets('capo shifts the shapes and says which key to play', (tester) async {
    await tester.pumpWidget(host(ChordsContent(number: 7, remote: _FakeRemote('[a]x'))));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kapodaster +'));
    await tester.pumpAndSettle();
    expect(find.text('gis'), findsOneWidget);
    expect(find.textContaining('kapodastrem na 1 progu'), findsOneWidget);
  });

  testWidgets('missing chords show a message, not a crash', (tester) async {
    await tester.pumpWidget(host(ChordsContent(number: 7, remote: _FakeRemote(null))));
    await tester.pumpAndSettle();
    expect(find.textContaining('Nie udało się wczytać akordów'), findsOneWidget);
  });

  testWidgets('the switch appears only for songs with chords', (tester) async {
    final remote = _FakeRemote('[a]x');
    Widget body(int n) => host(SongPageBody(
          content: 'Tekst pieśni',
          number: n,
          remote: remote,
          chordsMode: false,
          onModeChanged: (_) {},
        ));
    await tester.pumpWidget(body(7));
    await tester.pump();
    expect(find.text('Akordy'), findsOneWidget);
    await tester.pumpWidget(body(8));
    await tester.pump();
    expect(find.text('Akordy'), findsNothing);
    expect(find.text('Tekst pieśni'), findsOneWidget);
  });
}
