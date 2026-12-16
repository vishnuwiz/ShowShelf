import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/link_opener.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/state.dart';
import 'package:showshelf/tmdb.dart';

import 'fakes.dart';

const tess = Profile(username: 'tester', displayName: 'Tess', avatar: 2);

Finder scroller() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

Future<void> openAlpha(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  remoteShows.clear();
  addTearDown(remoteShows.clear);
  final before = Tmdb.instance;
  Tmdb.instance = fakeTmdb();
  addTearDown(() => Tmdb.instance = before);
  final s = AppState();
  addTearDown(s.dispose);
  await tester.pumpWidget(ShowShelfApp(state: s, profile: tess));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Discover').last);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Alpha Movie').first);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Where to watch'), 200, scrollable: scroller());
}

void main() {
  setUpAll(() => Haptics.enabled = false);
  tearDownAll(() => Haptics.enabled = true);

  group('Tmdb.providers link', () {
    test('keeps the TMDB watch page for the country, and none where TMDB gives none', () async {
      final t = fakeTmdb();
      expect((await t.providers(alphaMovie, 'US')).link.toString(), 'https://www.themoviedb.org/movie/100/watch');
      expect((await t.providers(alphaMovie, 'IN')).link, isNull);
    });

    test('a link that is not on themoviedb.org over https is dropped', () async {
      for (final bad in ['http://www.themoviedb.org/movie/100/watch', 'https://evil.example/movie/100/watch', 'javascript:alert(1)', '']) {
        final t = scriptedTmdb({
          '/movie/100/watch/providers': {
            'results': {
              'US': {
                'link': bad,
                'flatrate': [
                  {'provider_id': 8, 'provider_name': 'Netflix'},
                ],
              },
            },
          },
        });
        expect((await t.providers(alphaMovie, 'US')).link, isNull, reason: bad);
      }
    });
  });

  testWidgets('tapping a service, or See all options, opens the TMDB watch page', (tester) async {
    final opened = <Uri>[];
    final before = LinkOpener.open;
    LinkOpener.open = (u) async {
      opened.add(u);
      return true;
    };
    addTearDown(() => LinkOpener.open = before);
    await openAlpha(tester);
    await tester.ensureVisible(find.text('Netflix'));
    await tester.tap(find.text('Netflix'));
    await tester.pumpAndSettle();
    expect(opened.last.toString(), 'https://www.themoviedb.org/movie/100/watch');

    await tester.ensureVisible(find.text('See all options'));
    await tester.tap(find.text('See all options'));
    await tester.pumpAndSettle();
    expect(opened, hasLength(2));
  });

  testWidgets('when the link cannot be opened a toast says so', (tester) async {
    final before = LinkOpener.open;
    LinkOpener.open = (u) async => false;
    addTearDown(() => LinkOpener.open = before);
    await openAlpha(tester);
    await tester.ensureVisible(find.text('See all options'));
    await tester.tap(find.text('See all options'));
    await tester.pump();
    expect(find.text('Could not open TMDB. The link is copied.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
  });
}
