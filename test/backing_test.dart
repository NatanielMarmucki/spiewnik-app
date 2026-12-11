import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spiewnik/theme/theme.dart';
import 'package:spiewnik/view/widgets/backing_button.dart';
import 'package:spiewnik/viewmodel/backing_viewmodel.dart';

import 'support/fake_remote_content.dart';

void main() {
  late Directory tmp;
  late FakeRemote remote;
  late BackingViewModel vm;

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('backing');
    remote = FakeRemote(chordsText: null, dir: tmp);
  });
  tearDown(() {
    vm.dispose();
    tmp.deleteSync(recursive: true);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
    }
  }

  Future<void> pump(WidgetTester tester) async {
    vm = BackingViewModel(remote: remote, number: 14);
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      home: Scaffold(
        body: Column(children: [
          Builder(builder: (context) => BackingButton(viewModel: vm)),
          BackingErrorBanner(viewModel: vm),
        ]),
      ),
    ));
    await settle(tester);
  }

  testWidgets('not downloaded: offers the download with its size; offline shows the banner with a retry', (tester) async {
    await pump(tester);
    expect(find.text('Podkład 2,8 MB'), findsOneWidget);
    await tester.tap(find.text('Podkład 2,8 MB'));
    await settle(tester);
    expect(find.textContaining('Nie udało się pobrać podkładu'), findsOneWidget);
    expect(find.text('Ponów'), findsOneWidget);
    expect(remote.player.calls, isEmpty);
  });

  testWidgets('downloaded: play, the time, pause', (tester) async {
    File('${tmp.path}/remote/audio/0014-v1.mp3')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(2804505, 0));
    await pump(tester);
    expect(find.text('0:00'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Odtwórz podkład'));
    await settle(tester);
    expect(remote.player.calls, ['play']);
    await tester.tap(find.bySemanticsLabel('Wstrzymaj podkład'));
    await settle(tester);
    expect(remote.player.calls, ['play', 'pause']);
  });

  testWidgets('tapping the time opens a non-modal sheet with the slider and a close button', (tester) async {
    File('${tmp.path}/remote/audio/0014-v1.mp3')
      ..createSync(recursive: true)
      ..writeAsBytesSync(List.filled(2804505, 0));
    vm = BackingViewModel(remote: remote, number: 14);
    await tester.pumpWidget(MaterialApp(
      theme: lightTheme,
      home: Scaffold(body: Builder(builder: (context) => BackingButton(viewModel: vm))),
    ));
    await settle(tester);
    await tester.tap(find.text('0:00'));
    await tester.pumpAndSettle();
    expect(find.text('PODKŁAD'), findsOneWidget);
    expect(find.byType(Slider), findsOneWidget);
    expect(find.text('1:30'), findsOneWidget);
    await tester.tap(find.text('Zamknij'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.text('PODKŁAD'), findsNothing);
  });
}
