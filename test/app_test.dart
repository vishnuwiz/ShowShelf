import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/auth_service.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/list_store.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/omdb.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/screens/activity.dart';
import 'package:showshelf/review_store.dart';
import 'package:showshelf/state.dart';
import 'package:showshelf/theme.dart';
import 'package:showshelf/tmdb.dart';
import 'package:showshelf/ui/confetti.dart';
import 'package:showshelf/ui/kit.dart';
import 'package:showshelf/ui/reel.dart';

import 'fakes.dart';

const tess = Profile(username: 'tester', displayName: 'Tess', avatar: 2);

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Starts the app with [saved] as the person's library (empty when null) and a fake TMDB.
Future<AppState> boot(WidgetTester tester, {Map<String, dynamic>? saved, Tmdb? tmdb, AppUser? user}) async {
  phone(tester);
  remoteShows.clear();
  addTearDown(remoteShows.clear);
  final before = Tmdb.instance;
  Tmdb.instance = tmdb ?? fakeTmdb();
  addTearDown(() => Tmdb.instance = before);
  final s = AppState();
  if (saved != null) s.applyCloud(saved);
  addTearDown(s.dispose);
  await tester.pumpWidget(ShowShelfApp(state: s, profile: tess, user: user));
  await tester.pumpAndSettle();
  return s;
}

/// The vertical scroller of the screen on top.
Finder mainScroll() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

Future<void> tapTab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

/// Scrolls [f] into view, taps it and lets the screen settle.
Future<void> tapSeen(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => Haptics.enabled = false);
  tearDownAll(() => Haptics.enabled = true);

  testWidgets('a new account starts with empty states, never sample content', (tester) async {
    await boot(tester);
    expect(find.text('Welcome back, Tess'), findsOneWidget);
    expect(find.text('Your shelf is empty'), findsOneWidget);
    expect(find.text('Add series to your shelf to see their next episodes here.'), findsOneWidget);
    expect(find.text('Recently watched'), findsNothing);
    expect(find.text('Mark as watched'), findsNothing);

    await tapTab(tester, 'Library');
    expect(find.text('Your shelf is empty'), findsOneWidget);
    expect(find.text('Discover something'), findsOneWidget);

    await tapTab(tester, 'Calendar');
    expect(find.text('${monthNames[today.month - 1]} ${today.year}'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Nothing releases on this day'), findsOneWidget);

    await tapTab(tester, 'Profile');
    expect(find.text('Tess'), findsOneWidget);
    expect(find.text('@tester'), findsOneWidget);
    expect(find.text('No stats yet'), findsOneWidget);
  });

  testWidgets('home shows skeletons until the saved library arrives', (tester) async {
    phone(tester);
    final s = AppState(cloud: NeverCloud());
    addTearDown(s.dispose);
    await tester.pumpWidget(ShowShelfApp(state: s, profile: tess));
    await tester.pump();
    expect(find.byType(Shimmer), findsWidgets);
    expect(find.text('Your shelf is empty'), findsNothing);
    expect(find.text('Mark as watched'), findsNothing);
  });

  testWidgets('continue watching shows the next episode from TMDB, and marking it advances', (tester) async {
    final s = await boot(tester, saved: savedLibrary());
    expect(find.text('Beta Series'), findsWidgets);
    expect(find.text('Season 2 · Episode 2 · 52 min'), findsOneWidget);
    expect(find.text('Finale'), findsOneWidget);
    await tester.tap(find.text('Mark as watched'));
    await tester.pump();
    expect(find.text('Watched'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pump();
    expect(s.isWatched('t200', 2, 2), isTrue);
    expect(find.text('Series complete'), findsOneWidget); // it was the last episode of the last season
    expect(find.byType(ConfettiBurst), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3600));
    await tester.pumpAndSettle();
    expect(find.byType(ConfettiBurst), findsNothing);
    expect(find.text('Nothing in progress'), findsOneWidget); // every episode is watched now
  });

  testWidgets('up next and the library counters come from the saved library', (tester) async {
    final s = await boot(tester, saved: savedLibrary());
    expect(find.text('Season 2 · Episode 2'), findsOneWidget); // the next episode TMDB announced
    await tester.scrollUntilVisible(find.text('Watchlist'), 200, scrollable: mainScroll());
    await tester.drag(mainScroll(), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watchlist'));
    await tester.pumpAndSettle();
    expect(s.tab, 2);
    expect(s.libTab, 'plan');
    expect(find.text('Alpha Movie'), findsWidgets);
    expect(find.text('Beta Series'), findsNothing);
  });

  testWidgets('discover loads TMDB lists and filters by kind', (tester) async {
    await boot(tester);
    await tapTab(tester, 'Discover');
    expect(find.text('Trending this week'), findsOneWidget);
    expect(find.text('Popular movies'), findsOneWidget);
    expect(find.text('Popular TV series'), findsOneWidget);
    expect(find.text('Alpha Movie'), findsWidgets);
    await tester.tap(find.text('Movies'));
    await tester.pumpAndSettle();
    expect(find.text('Popular TV series'), findsNothing);
    expect(find.text('Popular movies'), findsOneWidget);
    await tester.ensureVisible(find.text('Anime')); // the chip row scrolls sideways
    await tester.pumpAndSettle();
    await tester.tap(find.text('Anime'));
    await tester.pumpAndSettle();
    expect(find.text('Popular anime'), findsOneWidget);
    expect(find.text('Epsilon Anime'), findsWidgets);
  });

  testWidgets('without a TMDB key discover says the catalogue is not connected', (tester) async {
    await boot(tester, tmdb: Tmdb(key: ''));
    await tapTab(tester, 'Discover');
    expect(find.text('The catalogue is not connected'), findsOneWidget);
    expect(find.text('Popular movies'), findsNothing);
  });

  testWidgets('library filters by status and shows the empty filter state', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Library');
    expect(find.text('Beta Series'), findsWidgets);
    expect(find.text('Alpha Movie'), findsWidgets);
    await tester.ensureVisible(find.text('Plan to watch').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan to watch').first);
    await tester.pumpAndSettle();
    expect(find.text('Alpha Movie'), findsWidgets);
    expect(find.text('Beta Series'), findsNothing);
    await tester.enterText(find.byType(TextField), 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('Nothing here yet'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Beta Series'), findsWidgets);
  });

  testWidgets('calendar lists the next episode TMDB announced for the shelf', (tester) async {
    await boot(tester, saved: savedLibrary(), tmdb: fakeTmdb(nextAir: today));
    await tapTab(tester, 'Calendar');
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Beta Series'), findsOneWidget);
    expect(find.text('Season 2 · Episode 2'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing releases on this day'), findsOneWidget);
  });

  testWidgets('finishing the last season shows the series pill, confetti and marks it completed', (tester) async {
    final s = await boot(tester, saved: savedLibrary());
    await tester.tap(find.text('Beta Series').first);
    await tester.pumpAndSettle();
    expect(find.text('Return'), findsOneWidget); // opens on season 2, with TMDB's episode names
    await tester.scrollUntilVisible(find.text('Mark season watched'), 200, scrollable: mainScroll());
    await tester.tap(find.text('Mark season watched'));
    await tester.pump();
    expect(find.text('Series complete'), findsOneWidget);
    expect(s.watchedCount(byId('t200')), 5);
    expect(s.status['t200'], 'completed');
    expect(s.confettiEpoch, 1);
    expect(find.byType(ConfettiBurst), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 3600));
    await tester.pumpAndSettle();
    expect(find.text('Series complete'), findsNothing);
    expect(find.byType(ConfettiBurst), findsNothing);
  });

  testWidgets('tapping an episode opens its details, and watched can be toggled there', (tester) async {
    final s = await boot(tester, saved: savedLibrary());
    await tester.tap(find.text('Beta Series').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Return'));
    await tester.pumpAndSettle();
    expect(find.text('Season 2 · Episode 1 · 5 Mar 2024 · 47 min'), findsOneWidget);
    expect(find.text('Everyone comes home, and nobody is glad.'), findsOneWidget);
    expect(find.textContaining('8.5'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Dee Director'), 200, scrollable: mainScroll());
    expect(find.text('Wil Writer'), findsOneWidget);
    expect(find.text('Gia Guest'), findsOneWidget);
    expect(find.text('Gaffer Gus'), findsNothing);
    expect(s.isWatched('t200', 2, 1), isTrue); // the saved library has it watched
    await tester.tap(find.byWidgetPredicate((w) => w is Tap && w.label == 'Mark as unwatched'));
    await tester.pump();
    expect(s.isWatched('t200', 2, 1), isFalse);
    // Next episode replaces this page; Back then lands on the series, not on episode 1.
    await tester.tap(find.byWidgetPredicate((w) => w is Tap && w.label == 'Next episode'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Season 2 · Episode 2'), findsOneWidget);
    await tester.tap(find.byWidgetPredicate((w) => w is IconBtn && w.label == 'Back'));
    await tester.pumpAndSettle();
    expect(find.text('Episodes'), findsOneWidget);
  });

  testWidgets('finishing one season of several shows the season pill and no confetti', (tester) async {
    final s = await boot(tester, saved: savedLibrary());
    s.markSeason('t200', 1);
    await tester.pump();
    expect(find.text('Season 1 complete'), findsOneWidget);
    expect(s.confetti, isFalse);
    expect(find.byType(ConfettiBurst), findsNothing);
    expect(s.status['t200'], 'watching');
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();
    expect(find.text('Season 1 complete'), findsNothing);
  });

  testWidgets('confetti draws nothing when the system asks for reduced motion', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Directionality(textDirection: TextDirection.ltr, child: ConfettiBurst()),
      ),
    );
    expect(find.byType(CustomPaint), findsNothing);
  });

  testWidgets('Watch stats draws its charts from dated watching', (tester) async {
    final handle = tester.ensureSemantics();
    final now = DateTime.now();
    int ago(int days) => DateTime(now.year, now.month, now.day - days, 12).millisecondsSinceEpoch;
    await boot(
      tester,
      saved: {
        ...savedLibrary(),
        'ratings': {'t200': 4},
        'watchedAt': {'t200-1-1': ago(0), 't200-1-2': ago(1), 't200-1-3': ago(2), 't200-2-1': ago(40)},
      },
    );
    await tapTab(tester, 'Profile');
    await tester.tap(find.text('Watch stats'));
    await tester.pumpAndSettle();

    expect(find.text('Total watch time'), findsOneWidget);
    expect(find.bySemanticsLabel('Current streak, 3 days'), findsOneWidget);
    for (final heading in ['Hours per month', 'Activity', 'Busiest weekday', 'Your shelf', 'How you rate', 'Series vs movies', 'Hours per year', 'Genre split']) {
      await tester.scrollUntilVisible(find.text(heading), 300, scrollable: mainScroll());
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
    handle.dispose();
  });

  testWidgets('watchlist button, rating and TMDB recommendations on a movie', (tester) async {
    final s = await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Discover');
    await tester.tap(find.text('Alpha Movie').first);
    await tester.pumpAndSettle();
    expect(find.text('In your watchlist'), findsWidgets);
    await tester.tap(find.text('In your watchlist').first);
    await tester.pump();
    expect(s.status['m100'], isNull);
    expect(find.text('Removed from watchlist'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.bySemanticsLabel('3 stars'));
    await tester.pumpAndSettle();
    expect(s.ratings['m100'], 3);
    await tester.scrollUntilVisible(find.text('Similar'), 200, scrollable: mainScroll());
    expect(find.text('Gamma Movie'), findsWidgets);
  });

  testWidgets('search uses TMDB for titles, people and trending, and shows no results', (tester) async {
    await boot(tester);
    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Recent searches'), findsOneWidget);
    expect(find.text('Titles you search for show up here.'), findsOneWidget);
    expect(find.text('Trending searches'), findsOneWidget);
    expect(find.text('Beta Series'), findsOneWidget); // a real trending title, not a fixed list
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pumpAndSettle();
    expect(find.text('Alpha Person'), findsOneWidget);
    expect(find.text('Alpha Movie'), findsWidgets);
    await tester.enterText(find.byType(TextField), 'qwerty');
    await tester.pumpAndSettle();
    expect(find.text('No matches'), findsOneWidget);
  });

  Future<void> openAnaActor(WidgetTester tester) async {
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Discover');
    await tester.tap(find.text('Alpha Movie').first);
    await tester.pumpAndSettle();
    await tapSeen(tester, find.text('Ana Actor')); // an older saved title: no id yet, so the page finds her by name
  }

  testWidgets('tapping a cast member opens their page, with the titles you have watched or shelved marked', (tester) async {
    await openAnaActor(tester);
    expect(find.text('Born 2 Apr 1985'), findsOneWidget);
    expect(find.text('Lisbon, Portugal'), findsOneWidget);
    expect(find.text('0 of 3'), findsOneWidget); // none completed yet
    expect(find.text('1 more in progress'), findsOneWidget); // Beta Series is being watched
    expect(find.text('The Hero · 2020'), findsOneWidget);
    expect(find.text('Mum · 2021'), findsOneWidget);
    expect(find.text('Late Night Chat'), findsNothing); // talk shows are not roles
    await tester.tap(find.text('On your shelf 2'));
    await tester.pumpAndSettle();
    expect(find.text('Mum · 2021'), findsOneWidget);
    expect(find.text('2018'), findsNothing); // Gamma Movie is not on the shelf
    await tester.tap(find.text('Mum · 2021'));
    await tester.pumpAndSettle();
    expect(find.text('Episodes'), findsOneWidget); // opens the series
  });

  testWidgets('a person page switches to their directing and writing credits', (tester) async {
    await openAnaActor(tester);
    await tester.tap(find.text('Directing and writing'));
    await tester.pumpAndSettle();
    expect(find.text('Director, Writer · 2018'), findsOneWidget);
    expect(find.text('0 of 1'), findsOneWidget);
  });

  testWidgets('a person in the search results opens their page', (tester) async {
    await boot(tester);
    await tester.tap(find.bySemanticsLabel('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'alpha');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alpha Person'));
    await tester.pumpAndSettle();
    expect(find.text('Born 2 Apr 1985'), findsOneWidget);
  });

  testWidgets('a series lists its cast too', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tester.tap(find.text('Beta Series').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Bo Actor'), 300, scrollable: mainScroll());
    expect(find.text('Ana Actor'), findsOneWidget);
  });

  testWidgets('profile shows the base numbers and leaves the charts to Watch stats', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Profile');
    expect(find.text('Episodes watched'), findsOneWidget);
    expect(find.text('4'), findsOneWidget); // four episodes of Beta Series
    expect(find.text('Favourite genres'), findsNothing);
    expect(find.text('Most-watched actors'), findsNothing);
    expect(find.text('Haptic feedback'), findsNothing); // lives in Settings now

    await tester.tap(find.text('Watch stats'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Genre split'), 300, scrollable: mainScroll());
    await tester.scrollUntilVisible(find.text('Drama'), 300, scrollable: mainScroll());
    expect(find.text('Drama'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Ana Actor'), 300, scrollable: mainScroll());
    expect(find.text('Most-watched actors'), findsOneWidget);
  });

  testWidgets('home offers random picks the person has not met, and shuffle draws again', (tester) async {
    final s = await boot(tester);
    await tester.scrollUntilVisible(find.text('Zeta Pick'), 200, scrollable: mainScroll());
    expect(find.text('Random picks'), findsOneWidget);
    expect(find.text('Zeta Pick'), findsOneWidget);
    expect(find.text('Eta Pick'), findsOneWidget);
    expect(find.text('Posterless Pick'), findsNothing);

    s.setStatus('m600', 'plan'); // on the shelf now, so no longer new to them
    await tester.pumpAndSettle();
    expect(find.text('Zeta Pick'), findsNothing);
    expect(find.text('Eta Pick'), findsOneWidget);

    await tester.tap(find.text('Shuffle'));
    await tester.pumpAndSettle();
    expect(Tmdb.instance.picks, isNotEmpty);
    expect(Tmdb.instance.picksLoading, isFalse);
  });

  testWidgets('random picks that fail show the reason and a way to try again', (tester) async {
    await boot(tester, tmdb: fakeTmdb(picksFail: true));
    await tester.scrollUntilVisible(find.text('Random picks'), 200, scrollable: mainScroll());
    expect(find.text('TMDB answered with error 503.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('without a TMDB key home has no random picks row', (tester) async {
    await boot(tester, tmdb: Tmdb(key: ''));
    expect(find.text('Random picks'), findsNothing);
  });

  testWidgets('calendar shows films and series coming out, and My shelf narrows it down', (tester) async {
    await boot(
      tester,
      tmdb: fakeTmdb(
        comingFilms: [movieJson(500, 'Omega Film', date: isoDate(today), poster: '/o.jpg')],
        comingSeries: [tvJson(501, 'Sigma Show', date: isoDate(today), poster: '/s.jpg')],
      ),
    );
    await tapTab(tester, 'Calendar');
    expect(find.text('Omega Film'), findsOneWidget);
    expect(find.text('Sigma Show'), findsOneWidget);
    expect(find.text('Movie'), findsOneWidget);
    expect(find.text('New series'), findsOneWidget);

    await tester.tap(find.text('My shelf'));
    await tester.pumpAndSettle();
    expect(find.text('Omega Film'), findsNothing);
    expect(find.text('Nothing releases on this day'), findsOneWidget);

    await tester.tap(find.text('All releases'));
    await tester.pumpAndSettle();
    expect(find.text('Omega Film'), findsOneWidget);
  });

  testWidgets('the reel spins while loading and stands still with reduced motion', (tester) async {
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Theme(data: ThemeData(extensions: [Ss.dark]), child: const Column(children: [ReelSpinner(), FilmStrip()])),
        ),
      ),
    );
    await tester.pumpAndSettle(); // would time out if the reel kept turning
    expect(find.byType(ReelSpinner), findsOneWidget);
  });

  testWidgets('OMDb scores show on a title when a key is set, and not otherwise', (tester) async {
    final before = Omdb.instance;
    addTearDown(() => Omdb.instance = before);
    Omdb.instance = Omdb(
      key: 'k',
      client: MockClient((_) async => http.Response(
        jsonEncode({
          'Response': 'True',
          'imdbRating': '8.8',
          'imdbVotes': '2,713,293',
          'Ratings': [
            {'Source': 'Rotten Tomatoes', 'Value': '87%'},
            {'Source': 'Metacritic', 'Value': '74/100'},
          ],
        }),
        200,
      )),
    );
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Discover');
    await tester.tap(find.text('Alpha Movie').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Scores'), 200, scrollable: mainScroll());
    expect(find.bySemanticsLabel('IMDb 8.8 out of 10, 2,713,293 votes'), findsOneWidget);
    expect(find.bySemanticsLabel('Rotten Tomatoes 87 percent'), findsOneWidget);
    expect(find.bySemanticsLabel('Metacritic 74 out of 100'), findsOneWidget);
    // All three tiles are the same height, whatever each one shows.
    final heights = {
      for (final l in ['IMDb 8.8 out of 10, 2,713,293 votes', 'Rotten Tomatoes 87 percent', 'Metacritic 74 out of 100']) tester.getSize(find.bySemanticsLabel(l)).height,
    };
    expect(heights, hasLength(1));
  });

  testWidgets('no OMDb key means no scores section', (tester) async {
    final before = Omdb.instance;
    addTearDown(() => Omdb.instance = before);
    Omdb.instance = Omdb(key: '');
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Discover');
    await tester.tap(find.text('Alpha Movie').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    expect(find.text('Scores'), findsNothing);
  });

  testWidgets('write, edit and delete a ShowShelf review', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'other', username: 'otto', displayName: 'Otto', avatar: 1, rating: 5, text: 'Otto loved it', createdAt: DateTime(2024, 1, 2)),
    ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());

    await tapSeen(tester, find.text('ShowShelf').last);
    expect(find.text('Otto loved it'), findsOneWidget);
    expect(find.text('Write a review'), findsWidgets);

    await tapSeen(tester, find.text('Write a review').last);
    await tapSeen(tester, find.text('Post'));
    expect(find.text('Write something first.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'My honest take');
    await tapSeen(tester, find.bySemanticsLabel('Give 4 of 5 stars'));
    await tapSeen(tester, find.text('Post'));
    expect(store.items.where((r) => r.uid == 'me').single.text, 'My honest take');
    expect(store.items.where((r) => r.uid == 'me').single.rating, 4);
    expect(store.items.where((r) => r.uid == 'me').single.username, 'tester'); // from the profile
    expect(find.text('My honest take'), findsOneWidget);
    expect(find.text('Write a review'), findsNothing); // one review each; edit instead

    await tapSeen(tester, find.text('Edit'));
    await tester.enterText(find.byType(TextField), 'Changed my mind');
    await tapSeen(tester, find.text('Save'));
    expect(store.items.where((r) => r.uid == 'me'), hasLength(1));
    expect(find.text('Changed my mind'), findsOneWidget);

    await tapSeen(tester, find.text('Delete'));
    await tapSeen(tester, find.text('Delete').last);
    expect(store.items.where((r) => r.uid == 'me'), isEmpty);
    expect(find.text('Write a review'), findsOneWidget);
  });

  testWidgets('spoiler reviews stay hidden until tapped', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'other', username: 'otto', displayName: 'Otto', avatar: 1, text: 'The butler did it', spoiler: true, createdAt: DateTime(2024, 1, 2)),
    ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);

    expect(find.text('Contains spoilers'), findsOneWidget);
    expect(find.text('The butler did it'), findsNothing);
    await tapSeen(tester, find.text('Contains spoilers'));
    expect(find.text('The butler did it'), findsOneWidget);

    // Marking your own review saves the flag.
    await tapSeen(tester, find.text('Write a review').last);
    await tester.enterText(find.byType(TextField), 'Twist ending');
    await tapSeen(tester, find.byType(SsSwitch));
    await tapSeen(tester, find.text('Post'));
    expect(store.items.where((r) => r.uid == 'me').single.spoiler, isTrue);
    expect(find.text('Twist ending'), findsOneWidget); // the author still reads it
  });

  testWidgets('follow a reviewer and read their reviews in Friends', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'other', username: 'otto', displayName: 'Otto', avatar: 1, text: 'Otto loved it', titleName: 'Alpha Movie', createdAt: DateTime(2024, 1, 2)),
      UserReview(titleId: 'm100', uid: 'third', username: 'thea', displayName: 'Thea', avatar: 2, text: 'Thea not followed', createdAt: DateTime(2024, 1, 3)),
    ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);

    await tapSeen(tester, find.text('Otto'));
    expect(find.text('@otto'), findsOneWidget);
    await tapSeen(tester, find.text('Follow'));
    expect(store.follows.single.followee, 'other');
    expect(store.follows.single.follower, 'me');
    expect(find.text('Following'), findsOneWidget);
    await tapSeen(tester, find.text('Following'));
    expect(store.follows, isEmpty);
    await tapSeen(tester, find.text('Follow'));
    expect(store.follows, hasLength(1));

    // Back to Home, then the Friends feed shows Otto's review but not Thea's.
    for (final e in find.byType(Navigator).evaluate().toList()) {
      final nav = (e as StatefulElement).state;
      if (nav is NavigatorState) nav.popUntil((r) => r.isFirst);
    }
    await tester.pumpAndSettle();
    await tapTab(tester, 'Profile');
    await tapSeen(tester, find.text('Friends'));
    expect(find.text('Following 1'), findsOneWidget);
    expect(find.text('Otto loved it'), findsOneWidget);
    expect(find.text('on Alpha Movie'), findsOneWidget);
    expect(find.text('Thea not followed'), findsNothing);
  });

  testWidgets('add a title to a new list from its page', (tester) async {
    final store = FakeListStore();
    final before = ListStore.instance;
    ListStore.instance = store;
    addTearDown(() => ListStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Add to list'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('Add to list'));

    await tester.enterText(find.byType(TextField), '   ');
    await tapSeen(tester, find.text('Create'));
    expect(find.text('Give the list a name.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Faves');
    await tapSeen(tester, find.text('Create'));
    expect(store.lists.single.name, 'Faves');
    expect(store.lists.single.items.single.id, 'm100');
    expect(store.lists.single.isPublic, isFalse);

    // Tapping the list takes the title out again.
    await tapSeen(tester, find.text('Faves'));
    expect(store.lists.single.items, isEmpty);
  });

  testWidgets('share, edit and open lists', (tester) async {
    final store = FakeListStore([
      const ShowList(id: 'mine1', owner: 'me', ownerName: 'tester', name: 'Faves', items: [ListItem(id: 'm100', title: 'Alpha Movie', year: 2020)]),
      const ShowList(id: 'abc123def456', owner: 'other', ownerName: 'otto', name: 'Otto picks', isPublic: true, items: [ListItem(id: 'm555', title: 'Zed Film')]),
    ]);
    final before = ListStore.instance;
    ListStore.instance = store;
    addTearDown(() => ListStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Profile');
    await tapSeen(tester, find.text('Make lists and share them'));
    expect(find.text('Faves'), findsOneWidget);

    // Someone else's list opens by its code, read-only.
    await tester.enterText(find.byType(TextField).last, 'nope');
    await tapSeen(tester, find.text('Open'));
    expect(find.text('No list with that code, or it is private.'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'abc123def456');
    await tapSeen(tester, find.text('Open'));
    expect(find.text('Otto picks'), findsWidgets);
    expect(find.text('Zed Film'), findsOneWidget);
    expect(find.text('Delete list'), findsNothing);
    await tapSeen(tester, find.byWidgetPredicate((w) => w is IconBtn && w.label == 'Back'));

    // Your own list: share it, take a title out, delete it.
    await tapSeen(tester, find.text('Faves'));
    expect(find.text('Copy share code'), findsNothing);
    await tapSeen(tester, find.byType(SsSwitch));
    expect(store.lists.firstWhere((l) => l.id == 'mine1').isPublic, isTrue);
    expect(find.text('Copy share code'), findsOneWidget);
    await tapSeen(tester, find.byWidgetPredicate((w) => w is IconBtn && w.label == 'Remove Alpha Movie'));
    expect(store.lists.firstWhere((l) => l.id == 'mine1').items, isEmpty);
    await tapSeen(tester, find.text('Delete list'));
    await tapSeen(tester, find.text('Delete'));
    expect(store.lists.where((l) => l.id == 'mine1'), isEmpty);
  });

  testWidgets('Edit and Delete size to their text instead of stretching across the card', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'me', username: 'tester', displayName: 'Tester', avatar: 1, rating: 5, text: 'Mine', createdAt: DateTime(2024, 1, 2)),
    ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);

    // The test font is wide, so a row may wrap here; what matters is that a button is no wider than its word.
    for (final label in ['Edit your review', 'Delete your review']) {
      final box = find.byWidgetPredicate((w) => w is Tap && w.label == label);
      expect(tester.getSize(box).width, lessThan(140), reason: label);
    }
  });

  testWidgets('like, dislike and reply on a ShowShelf review', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'other', username: 'otto', displayName: 'Otto', avatar: 1, rating: 5, text: 'Otto loved it', createdAt: DateTime(2024, 1, 2)),
    ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);

    // Like, switch to dislike, then take it back.
    await tapSeen(tester, find.bySemanticsLabel('Like this review, 0'));
    expect(store.items.single.votes, {'me': 1});
    expect(find.bySemanticsLabel('Like this review, 1'), findsOneWidget);
    await tapSeen(tester, find.bySemanticsLabel('Dislike this review, 0'));
    expect(store.items.single.votes, {'me': -1});
    expect(find.bySemanticsLabel('Like this review, 0'), findsOneWidget);
    await tapSeen(tester, find.bySemanticsLabel('Dislike this review, 1'));
    expect(store.items.single.votes, isEmpty);

    // Reply, see it, like it, delete it.
    await tapSeen(tester, find.text('Reply').first);
    await tapSeen(tester, find.byWidgetPredicate((w) => w is Tap && w.label == 'Post reply'));
    expect(find.text('Write something first.'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Agreed, great film');
    await tapSeen(tester, find.byWidgetPredicate((w) => w is Tap && w.label == 'Post reply'));
    expect(store.replies.single.text, 'Agreed, great film');
    expect(store.replies.single.reviewId, 'm100_other');
    expect(store.replies.single.username, 'tester');
    expect(find.text('1 reply'), findsOneWidget);

    await tapSeen(tester, find.text('1 reply'));
    expect(find.text('Agreed, great film'), findsOneWidget);
    await tapSeen(tester, find.bySemanticsLabel('Like this reply, 0'));
    expect(store.replies.single.votes, {'me': 1});
    await tapSeen(tester, find.bySemanticsLabel('Delete this reply'));
    expect(store.replies, isEmpty);
  });

  testWidgets('replies and likes reach the author in Activity', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'other', username: 'otto', displayName: 'Otto', avatar: 1, text: 'Otto loved it', createdAt: DateTime(2024, 1, 2)),
    ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);

    await tapSeen(tester, find.bySemanticsLabel('Like this review, 0'));
    expect(store.activity.single.to, 'other');
    expect(store.activity.single.kind, 'like');
    expect(store.activity.single.username, 'tester');

    // Liking again after taking it back does not notify twice.
    await tapSeen(tester, find.bySemanticsLabel('Like this review, 1'));
    await tapSeen(tester, find.bySemanticsLabel('Like this review, 0'));
    expect(store.activity, hasLength(1));

    await tapSeen(tester, find.text('Reply').first);
    await tester.enterText(find.byType(TextField), 'Agreed, great film');
    await tapSeen(tester, find.byWidgetPredicate((w) => w is Tap && w.label == 'Post reply'));
    expect(store.activity.map((a) => a.kind), ['like', 'reply']);
    expect(store.activity.last.snippet, 'Agreed, great film');
  });

  testWidgets('Activity lists what happened to your review and clears the dot', (tester) async {
    final store = FakeReviewStore()
      ..activity.addAll([
        ActivityItem(id: 'a1', to: 'me', from: 'other', kind: 'reply', targetType: 'review', targetId: 'm100_me', titleId: 'm100', titleName: 'Alpha Movie', username: 'otto', displayName: 'Otto', avatar: 1, snippet: 'Nice take', createdAt: DateTime(2024, 1, 2)),
        ActivityItem(id: 'a2', to: 'me', from: 'zed', kind: 'like', targetType: 'reply', targetId: 'r1', titleId: 'm100', titleName: 'Alpha Movie', username: 'zed', displayName: 'Zed', avatar: 2, createdAt: DateTime(2024, 1, 3)),
        ActivityItem(id: 'a3', to: 'someone-else', from: 'zed', kind: 'like', targetType: 'review', targetId: 'm100_x', titleId: 'm100', titleName: 'Alpha Movie', username: 'zed', displayName: 'Zed', avatar: 2),
      ]);
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));

    await tapSeen(tester, find.bySemanticsLabel('Activity, new replies and likes'));
    expect(find.text('Otto replied to your review of Alpha Movie'), findsOneWidget);
    expect(find.text('Nice take'), findsOneWidget);
    expect(find.text('Zed liked your reply'), findsOneWidget);
    expect(find.textContaining('someone-else'), findsNothing);
    expect(store.activity.where((a) => a.to == 'me').every((a) => a.read), isTrue);

    await tapSeen(tester, find.descendant(of: find.byType(ActivityScreen), matching: find.byType(IconBtn)));
    expect(find.bySemanticsLabel('Activity'), findsOneWidget); // no more "new" in the label
  });

  testWidgets('a failed like is taken back and says so', (tester) async {
    final store = FakeReviewStore([
      UserReview(titleId: 'm100', uid: 'other', username: 'otto', displayName: 'Otto', avatar: 1, text: 'Otto loved it', createdAt: DateTime(2024, 1, 2)),
    ])..failSocial = true;
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);
    await tapSeen(tester, find.bySemanticsLabel('Like this review, 0'));
    expect(find.text('Could not save'), findsOneWidget);
    expect(find.bySemanticsLabel('Like this review, 0'), findsOneWidget);
  });

  test('parseVotes keeps only likes and dislikes and counts them', () {
    final v = parseVotes({'a': 1, 'b': -1, 'c': 2, 'd': 'x', 3: 1});
    expect(v, {'a': 1, 'b': -1});
    expect(v.likes, 1);
    expect(v.dislikes, 1);
    expect(parseVotes(null), isEmpty);
  });

  testWidgets('a failed post keeps what was typed and says so', (tester) async {
    final store = FakeReviewStore()..failSave = true;
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);
    expect(find.text('No ShowShelf reviews yet. Be the first.'), findsOneWidget);
    await tapSeen(tester, find.text('Write a review').last);
    await tester.enterText(find.byType(TextField), 'Will not save');
    await tapSeen(tester, find.text('Post'));
    expect(find.text('Could not post your review. Check your connection and try again.'), findsOneWidget);
    expect(find.text('Will not save'), findsOneWidget);
  });

  testWidgets('a movie shows TMDB reviews, long ones expand, and a title with none says so', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Discover');
    await tester.tap(find.text('Alpha Movie').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Rae Reader'), 200, scrollable: mainScroll());
    expect(find.text('Reviews'), findsOneWidget);
    expect(find.text('Rae Reader'), findsOneWidget);
    expect(find.textContaining('3 Mar 2024'), findsOneWidget);
    expect(find.text('Older Owen'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Read more'), 100, scrollable: mainScroll());
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(find.text('Show less'), findsOneWidget);
    expect(find.text('Reviews are written by TMDB users and are not endorsed by ShowShelf.'), findsOneWidget);
  });

  testWidgets('a movie says where to watch it in the device country, with the data credit', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tapTab(tester, 'Discover');
    await tester.tap(find.text('Alpha Movie').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Where to watch'), 200, scrollable: mainScroll());
    expect(find.text('Netflix'), findsOneWidget);
    expect(find.text('Apple TV'), findsWidgets); // rent and buy
    expect(find.text('Availability in US from JustWatch, via TMDB.'), findsOneWidget);
  });

  testWidgets('a series with no providers says it is not listed', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tester.tap(find.text('Beta Series').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Not listed on a streaming service in US yet.'), 200, scrollable: mainScroll());
    expect(find.text('Where to watch'), findsOneWidget);
  });

  testWidgets('a series with no reviews shows an empty state', (tester) async {
    await boot(tester, saved: savedLibrary());
    await tester.tap(find.text('Beta Series').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('No reviews yet. TMDB has none for this title.'), 200, scrollable: mainScroll());
    expect(find.text('Reviews'), findsOneWidget);
  });

  testWidgets('ShowShelf reviews explain when the Firestore rules are not published', (tester) async {
    final store = FakeReviewStore()..failList = FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
    final before = ReviewStore.instance;
    ReviewStore.instance = store;
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    await tapTab(tester, 'Discover');
    await tapSeen(tester, find.text('Alpha Movie').first);
    await tester.scrollUntilVisible(find.text('Reviews'), 200, scrollable: mainScroll());
    await tapSeen(tester, find.text('ShowShelf').last);
    expect(find.textContaining('not switched on yet'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('the header has one bell, and it opens Activity (not the calendar or Friends)', (tester) async {
    final before = ReviewStore.instance;
    ReviewStore.instance = FakeReviewStore();
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    expect(find.byWidgetPredicate((w) => w is IconBtn && w.label == 'Friends'), findsNothing);
    expect(find.byWidgetPredicate((w) => w is IconBtn && w.label.startsWith('Releases calendar')), findsNothing);
    expect(find.byWidgetPredicate((w) => w is IconBtn && w.icon == I.chat), findsNothing);
    final bell = find.byWidgetPredicate((w) => w is IconBtn && w.label == 'Activity');
    expect(bell, findsOneWidget);
    expect((tester.widget(bell) as IconBtn).icon, I.bell);
    await tapSeen(tester, bell);
    expect(find.byType(ActivityScreen), findsOneWidget);
  });

  testWidgets('Friends is a row on Profile, and the brand name stays on one line', (tester) async {
    final before = ReviewStore.instance;
    ReviewStore.instance = FakeReviewStore();
    addTearDown(() => ReviewStore.instance = before);
    await boot(tester, saved: savedLibrary(), user: const AppUser(uid: 'me'));
    final brand = find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText() == 'ShowShelf');
    expect(brand, findsOneWidget);
    expect(tester.getSize(brand).height, lessThan(40)); // one line, not wrapped
    await tapTab(tester, 'Profile');
    await tester.scrollUntilVisible(find.text('Friends'), 200, scrollable: mainScroll());
    expect(find.text('Friends'), findsOneWidget);
    expect(find.text('People you follow and what they review'), findsOneWidget);
  });
}
