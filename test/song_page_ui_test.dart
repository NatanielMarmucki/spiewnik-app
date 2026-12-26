import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:spiewnik/model/app_settings_model.dart';
import 'package:spiewnik/model/font_size_model.dart';
import 'package:spiewnik/theme/theme.dart';
import 'package:spiewnik/view/score_content.dart';
import 'package:spiewnik/view/song_detail_view.dart';
import 'package:spiewnik/data/remote_content.dart';
import 'package:spiewnik/model/song_model.dart';
import 'package:spiewnik/theme/app_colors.dart';
import 'package:spiewnik/theme/score_colors.dart';
import 'package:spiewnik/view/widgets/song_content.dart';
import 'package:spiewnik/viewmodel/song_viewmodel.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'support/fake_remote_content.dart';
import 'support/fakes/fake_song_repository.dart';
import 'support/platform_fakes.dart';

const _svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 540 2000"><path fill="#1B1A17" d="M0 0h540v2000h-540z"/></svg>';

void main() {
  late Directory tmp;
  late AppSettingsModel settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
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

  SongPageBody page(FakeRemote remote) =>
      SongPageBody(content: 'Tekst pieśni', score: (number: 7, remote: remote), showScore: true);

  /// The whole song screen; the songbook has songs 7, 8 (without a score) and 14.
  Future<void> openSong(WidgetTester tester, int number) async {
    final wakelock = FakeWakelock()..install();
    addTearDown(wakelock.uninstall);
    final viewModel = SongViewModel(FakeSongRepository([
      for (final n in [7, 8, 14]) Song(number: n, title: 'Pieśń $n', content: 'treść $n', favorite: false),
    ]));
    await tester.pumpWidget(Provider<RemoteContent?>.value(
      value: FakeRemote(svg: _svg, dir: tmp),
      child: host(SongDetailView(song: viewModel.findSongByNumber(number)!, viewModel: viewModel)),
    ));
    await settle(tester);
  }

  group('note button', () {
    testWidgets('switches between the text and the score, looks active and is remembered', (tester) async {
      await openSong(tester, 7);
      expect(find.byType(SvgPicture), findsNothing);
      expect(tester.widget<ScoreButton>(find.byType(ScoreButton)).active, isFalse);

      await tester.tap(find.byTooltip('Pokaż nuty lub akordy'));
      await settle(tester);
      expect(find.byType(SvgPicture), findsOneWidget);
      Color? circle() {
        final container = find.ancestor(of: find.byIcon(Icons.music_note), matching: find.byType(Container)).first;
        return (tester.widget<Container>(container).decoration! as BoxDecoration).color;
      }

      expect(circle(), AppColors.light.accent);
      expect(tester.getSize(find.byType(ScoreButton)).shortestSide, greaterThanOrEqualTo(48));
      expect(tester.getCenter(find.byType(ScoreButton)).dx,
          greaterThan(tester.getCenter(find.byTooltip('Dodaj do ulubionych')).dx));
      expect(tester.widget<Icon>(find.byIcon(Icons.music_note)).color, AppColors.light.onAccent);
      expect((await SharedPreferences.getInstance()).getBool('songViewScore'), isTrue);

      await tester.tap(find.byTooltip('Pokaż tekst'));
      await settle(tester);
      expect(find.byType(SvgPicture), findsNothing);
      expect(circle(), isNull);
    });

    testWidgets('is not there for a song without a score', (tester) async {
      SharedPreferences.setMockInitialValues({'songViewScore': true});
      await openSong(tester, 8);
      expect(find.byType(ScoreButton), findsNothing);
      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('goes away when scores are switched off in settings', (tester) async {
      SharedPreferences.setMockInitialValues({'songViewScore': true});
      await openSong(tester, 7);
      expect(find.byType(SvgPicture), findsOneWidget);
      await settings.setScoresEnabled(false);
      await settle(tester);
      expect(find.byType(ScoreButton), findsNothing);
      expect(find.byType(SvgPicture), findsNothing);
    });
  });

  testWidgets('held sideways, the text, the score and the player keep clear of the camera cutout', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(844, 390);
    tester.view.padding = const FakeViewPadding(left: 59, right: 59);
    await openSong(tester, 14);
    void clear(Finder finder) {
      final rect = tester.getRect(finder);
      expect(rect.left, greaterThanOrEqualTo(59), reason: '$finder');
      expect(rect.right, lessThanOrEqualTo(844 - 59), reason: '$finder');
    }

    clear(find.byType(SongContent));
    clear(find.byIcon(Icons.download_outlined));
    await tester.tap(find.byTooltip('Pokaż nuty lub akordy'));
    await settle(tester);
    clear(find.byType(SvgPicture));
  });

  group('score view', () {
    testWidgets('fills the width and asks for the layout that fits it', (tester) async {
      addTearDown(tester.view.reset);
      tester.view.devicePixelRatio = 1;
      for (final (width, narrow) in [(390.0, true), (844.0, false)]) {
        tester.view.physicalSize = Size(width, 800);
        final remote = FakeRemote(svg: _svg, dir: tmp);
        await tester.pumpWidget(host(page(remote)));
        await settle(tester);
        expect(remote.narrowAsked, [narrow]);
        expect(tester.getSize(find.byType(SvgPicture)).width, width);
      }
    });

    testWidgets('a failure shows a message and a retry, not a crash', (tester) async {
      await tester.pumpWidget(host(page(FakeRemote(svg: null, dir: tmp))));
      await settle(tester);
      expect(find.text('Nie udało się wczytać nut lub akordów'), findsOneWidget);
      expect(find.text('Spróbuj ponownie'), findsOneWidget);
    });

    testWidgets('the colors of the file become the colors of the theme', (tester) async {
      late ScoreColorMapper mapper;
      await tester.pumpWidget(MaterialApp(
        theme: darkTheme,
        home: Builder(builder: (context) {
          mapper = ScoreColorMapper.of(context);
          return const SizedBox();
        }),
      ));
      Color map(int color) => mapper.substitute(null, 'path', 'fill', Color(color));
      expect(map(0xFF1B1A17), darkTheme.colorScheme.onSurface);
      expect(map(0xFF7A5518), AppColors.dark.accent);
      expect(map(0xFF123456), const Color(0xFF123456));
    });

    testWidgets('a swipe turns the page, but moves the score while it is zoomed in', (tester) async {
      SharedPreferences.setMockInitialValues({'songViewScore': true});
      await openSong(tester, 7);

      final center = tester.getCenter(find.byType(InteractiveViewer));
      final left = await tester.startGesture(center - const Offset(20, 0));
      final right = await tester.startGesture(center + const Offset(20, 0));
      for (var i = 0; i < 10; i++) {
        await left.moveBy(const Offset(-10, 0));
        await right.moveBy(const Offset(10, 0));
        await tester.pump();
      }
      await left.up();
      await right.up();
      await settle(tester);
      await tester.fling(find.byType(InteractiveViewer), const Offset(-300, 0), 1500);
      await settle(tester);
      expect(find.text('7. Pieśń 7'), findsOneWidget, reason: 'zoomed in: the page stays');

      // Turning the page from the bar starts the next score at full width, so a swipe turns pages again.
      tester.widget<PageView>(find.byType(PageView)).controller!.jumpToPage(2);
      await settle(tester);
      expect(find.text('14. Pieśń 14'), findsOneWidget);
      await tester.fling(find.byType(InteractiveViewer), const Offset(300, 0), 1500);
      await tester.pumpAndSettle();
      expect(find.text('8. Pieśń 8'), findsOneWidget);
    });
  });
}
