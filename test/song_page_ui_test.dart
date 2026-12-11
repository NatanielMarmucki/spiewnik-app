import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spiewnik/model/app_settings_model.dart';
import 'package:spiewnik/model/font_size_model.dart';
import 'package:spiewnik/theme/theme.dart';
import 'package:spiewnik/view/chords_content.dart';
import 'package:spiewnik/view/widgets/chords_dock.dart';

import 'support/fake_remote_content.dart';

void main() {
  late Directory tmp;
  late AppSettingsModel settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'chordsEnabled': true});
    tmp = Directory.systemTemp.createTempSync('song_page');
    settings = AppSettingsModel();
    await settings.loaded;
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Widget host(Widget child) => MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => FontSizeModel()),
          ChangeNotifierProvider<AppSettingsModel>.value(value: settings),
        ],
        child: MaterialApp(theme: lightTheme, home: Scaffold(body: child)),
      );

  /// Real file IO (the backing check) finishes outside fake time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump();
    }
  }

  SongPageBody page(FakeRemote remote, int number, {bool chords = false, int transpose = 0, ValueChanged<bool>? onMode}) =>
      SongPageBody(
        content: 'Tekst pieśni',
        number: number,
        remote: remote,
        chordsMode: chords,
        transpose: transpose,
        onModeChanged: onMode ?? (_) {},
      );

  group('top row', () {
    testWidgets('tabs only with chords, backing only with audio, nothing without both', (tester) async {
      final remote = FakeRemote(chordsText: '[a]x', dir: tmp);
      await tester.pumpWidget(host(page(remote, 7)));
      await settle(tester);
      expect(find.text('Akordy'), findsOneWidget);
      expect(find.textContaining('Podkład'), findsNothing);

      await tester.pumpWidget(host(page(remote, 14)));
      await settle(tester);
      expect(find.text('Akordy'), findsOneWidget);
      expect(find.text('Podkład 2,8 MB'), findsOneWidget);

      await tester.pumpWidget(host(page(remote, 8)));
      await settle(tester);
      expect(find.text('Akordy'), findsNothing);
      expect(find.text('Tekst pieśni'), findsOneWidget);
    });

    testWidgets('chords switched off in settings: no tabs, the backing track stays', (tester) async {
      await settings.setChordsEnabled(false);
      final remote = FakeRemote(chordsText: '[a]x', dir: tmp);
      await tester.pumpWidget(host(page(remote, 14, chords: true)));
      await settle(tester);
      expect(find.text('Akordy'), findsNothing);
      expect(find.text('Podkład 2,8 MB'), findsOneWidget);
      expect(find.text('Tekst pieśni'), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getBool('chordsEnabled'), isFalse);
    });

    testWidgets('tapping a tab reports the mode', (tester) async {
      bool? picked;
      await tester.pumpWidget(host(page(FakeRemote(chordsText: '[a]x', dir: tmp), 7, onMode: (v) => picked = v)));
      await settle(tester);
      await tester.tap(find.text('Akordy'));
      expect(picked, isTrue);
    });
  });

  group('chords view', () {
    testWidgets('shows chords over the text, transposed', (tester) async {
      final remote = FakeRemote(chordsText: '{title: T}\n[a]Gdy [G]sam\n{comment: Przejście: F}', dir: tmp);
      await tester.pumpWidget(host(page(remote, 7, chords: true, transpose: 2)));
      await settle(tester);
      expect(find.text('h'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('Gdy'), findsOneWidget);
      expect(find.text('Przejście: F'), findsOneWidget);
    });

    testWidgets('a failure shows a message and a retry, not a crash', (tester) async {
      await tester.pumpWidget(host(page(FakeRemote(chordsText: null, dir: tmp), 7, chords: true)));
      await settle(tester);
      expect(find.text('Nie udało się wczytać akordów'), findsOneWidget);
      expect(find.text('Spróbuj ponownie'), findsOneWidget);
    });
  });

  group('ChordsDock', () {
    testWidgets('steps, resets and resizes', (tester) async {
      final log = <String>[];
      await tester.pumpWidget(host(Align(
        alignment: Alignment.bottomCenter,
        child: ChordsDock(
          transpose: 2,
          onTranspose: (d) => log.add('t$d'),
          onReset: () => log.add('reset'),
          onSmaller: () => log.add('smaller'),
          onLarger: () => log.add('larger'),
        ),
      )));
      expect(find.text('+2'), findsOneWidget);
      expect(find.text('zeruj'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Obniż o półton'));
      await tester.tap(find.bySemanticsLabel('Podnieś o półton'));
      await tester.tap(find.text('+2'));
      await tester.tap(find.text('A−'));
      await tester.tap(find.text('A+'));
      expect(log, ['t-1', 't1', 'reset', 'smaller', 'larger']);
      expect(ChordsDock.valueLabel(-3), '−3');
      expect(ChordsDock.valueLabel(0), '0');
    });
  });
}
