import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/screens/trailer.dart';
import 'package:showshelf/state.dart';
import 'package:showshelf/tmdb.dart';

import 'fakes.dart';

const tess = Profile(username: 'tester', displayName: 'Tess', avatar: 2);

Finder scroller() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

/// Starts the app with the fake TMDB and opens Alpha Movie (or Beta Series) from Discover.
Future<void> openTitle(WidgetTester tester, String title) async {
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
  await tester.tap(find.text(title).first);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => Haptics.enabled = false);
  tearDownAll(() => Haptics.enabled = true);

  group('Tmdb.trailer', () {
    test('picks the newest official trailer, ignoring Vimeo, clips and malformed keys', () async {
      final t = await fakeTmdb().trailer(alphaMovie);
      expect(t?.key, 'new12345678');
      expect(t?.teaser, isFalse);
      expect(t?.uri.toString(), 'https://www.youtube.com/watch?v=new12345678');
    });

    test('a title with no video has no trailer', () async {
      expect(await fakeTmdb().trailer(betaSeries), isNull);
    });

    test('a trailer in another language is used when there is no English one, and English wins when there is', () async {
      final only = scriptedTmdb({
        '/movie/100/videos': {
          'results': [
            {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'hindi123456', 'name': 'Trailer', 'iso_639_1': 'hi'},
          ],
        },
      });
      expect((await only.trailer(alphaMovie))?.key, 'hindi123456');
      final both = scriptedTmdb({
        '/movie/100/videos': {
          'results': [
            {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'hindi123456', 'name': 'Trailer', 'iso_639_1': 'hi', 'published_at': '2024-09-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'english1234', 'name': 'Trailer', 'iso_639_1': 'en', 'published_at': '2024-01-01T00:00:00.000Z'},
          ],
        },
      });
      expect((await both.trailer(alphaMovie))?.key, 'english1234');
    });

    test('a teaser is used when there is no trailer', () async {
      final tmdb = scriptedTmdb({
        '/movie/100/videos': {
          'results': [
            {'site': 'YouTube', 'type': 'Teaser', 'official': false, 'key': 'teaser00001', 'name': 'Teaser'},
          ],
        },
      });
      final t = await tmdb.trailer(alphaMovie);
      expect(t?.teaser, isTrue);
    });
  });

  testWidgets('a movie with a trailer shows Watch trailer, which opens it on YouTube', (tester) async {
    final opened = <Uri>[];
    final before = LinkOpener.open;
    LinkOpener.open = (u) async {
      opened.add(u);
      return true;
    };
    addTearDown(() => LinkOpener.open = before);
    await openTitle(tester, 'Alpha Movie');
    expect(find.text('Watch trailer'), findsOneWidget);
    await tester.ensureVisible(find.text('Watch trailer'));
    await tester.tap(find.text('Watch trailer'));
    await tester.pumpAndSettle();
    expect(opened.single.toString(), 'https://www.youtube.com/watch?v=new12345678');
  });

  testWidgets('when YouTube cannot be opened the link is copied and a toast says so', (tester) async {
    final before = LinkOpener.open;
    LinkOpener.open = (u) async => false;
    addTearDown(() => LinkOpener.open = before);
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await openTitle(tester, 'Alpha Movie');
    await tester.ensureVisible(find.text('Watch trailer'));
    await tester.tap(find.text('Watch trailer'));
    await tester.pump();
    expect(copied, 'https://www.youtube.com/watch?v=new12345678');
    expect(find.text('Could not open YouTube. The link is copied.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4)); // let the toast's timer finish
  });

  testWidgets('a series with no trailer shows no trailer button', (tester) async {
    await openTitle(tester, 'Beta Series');
    expect(find.text('Watch trailer'), findsNothing);
    expect(find.text('Watch teaser'), findsNothing);
  });
}
