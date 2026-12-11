import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spiewnik/theme/theme.dart';
import 'package:spiewnik/view/widgets/backing_bar.dart';

import 'support/fake_remote_content.dart';

void main() {
  late Directory tmp;
  late FakeRemote remote;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('backing');
    remote = FakeRemote(chordsText: null, dir: tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      home: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: BackingBar(number: 14, remote: remote))),
    ));
    await settle(tester);
  }

  void stored() => File('${tmp.path}/remote/audio/0014-v1.mp3')
    ..createSync(recursive: true)
    ..writeAsBytesSync(List.filled(2804505, 0));

  testWidgets('not downloaded: offers the download with its size; offline shows the error with a retry', (tester) async {
    await pump(tester);
    expect(find.text('Podkład 2,8 MB'), findsOneWidget);
    await tester.tap(find.text('Podkład 2,8 MB'));
    await settle(tester);
    expect(find.textContaining('Nie udało się pobrać podkładu'), findsOneWidget);
    expect(find.text('Ponów'), findsOneWidget);
    expect(remote.player.calls, isEmpty);
  });

  testWidgets('downloaded: play, pause, a slider and the time', (tester) async {
    stored();
    await pump(tester);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('0:00 / 1:30'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Odtwórz podkład'));
    await settle(tester);
    expect(remote.player.calls, ['play']);
    await tester.tap(find.bySemanticsLabel('Wstrzymaj podkład'));
    await settle(tester);
    expect(remote.player.calls, ['play', 'pause']);
  });
}
