import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/state.dart';

import 'test_shows.dart';

Future<AppState> boot(WidgetTester tester, {void Function(AppState s)? setup}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final s = AppState();
  setup?.call(s);
  addTearDown(s.dispose);
  await tester.pumpWidget(ShowShelfApp(state: s));
  await tester.pumpAndSettle();
  return s;
}

/// The vertical scroller of the screen on top.
Finder mainScroll() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

Future<void> tapTab(WidgetTester tester, String name) async {
  await tester.tap(find.text(name).last);
  await tester.pumpAndSettle();
}

void main() {
  setUp(remoteShows.clear);
  tearDown(remoteShows.clear);

  testWidgets('a new person sees honest empty states, not sample content', (tester) async {
    await boot(tester);
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Your shelf is empty'), findsOneWidget);
    expect(find.text('No upcoming releases'), findsOneWidget);
    expect(find.text('Nothing finished yet'), findsOneWidget);
    expect(find.text('Mark as watched'), findsNothing);
  });

  testWidgets('home greets the person by their display name', (tester) async {
    await boot(
      tester,
      setup: (s) => s.profile = UserProfile(username: 'maya', displayName: 'Maya', avatar: 2, created: DateTime(2026, 1, 5)),
    );
    expect(find.text('Welcome back, Maya'), findsOneWidget);
  });

  testWidgets('continue card shows the next episode, and marking it advances', (tester) async {
    final s = await boot(
      tester,
      setup: (s) {
        testShow('t1', title: 'Night Shift');
        s.status['t1'] = 'watching';
      },
    );
    expect(find.text('Night Shift'), findsWidgets);
    expect(find.text('Season 1 · Episode 1'), findsOneWidget);
    await tester.tap(find.text('Mark as watched'));
    await tester.pump();
    expect(find.text('Watched'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1300));
    await tester.pumpAndSettle();
    expect(find.text('Season 1 · Episode 2'), findsOneWidget);
    expect(s.isWatched('t1', 1, 1), isTrue);
  });

  testWidgets('library: empty shelf, then filters on a real shelf', (tester) async {
    final s = await boot(tester);
    await tapTab(tester, 'Library');
    expect(find.text('Your shelf is empty'), findsOneWidget);
    expect(find.text('Discover something'), findsOneWidget);

    testShow('m1', kind: Kind.movie, title: 'Quiet Harbour');
    s.setStatus('m1', 'plan');
    await tester.pumpAndSettle();
    expect(find.text('Quiet Harbour'), findsWidgets);
    await tester.ensureVisible(find.text('Dropped').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dropped').first);
    await tester.pumpAndSettle();
    expect(find.text('Nothing here yet'), findsOneWidget);
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Quiet Harbour'), findsWidgets);
  });

  testWidgets('library tile on home opens the filtered library', (tester) async {
    final s = await boot(tester);
    await tester.scrollUntilVisible(find.text('Watchlist'), 200, scrollable: mainScroll());
    await tester.drag(mainScroll(), const Offset(0, -150));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watchlist'));
    await tester.pumpAndSettle();
    expect(s.tab, 2);
    expect(s.libTab, 'plan');
  });

  testWidgets('calendar lists a tracked title on its release date, and is empty otherwise', (tester) async {
    await boot(
      tester,
      setup: (s) {
        testShow('t2', title: 'Long Winter', next: today, nextLabel: 'Season 2 · Episode 3');
        s.status['t2'] = 'watching';
      },
    );
    await tapTab(tester, 'Calendar');
    expect(find.text('${monthNames[today.month - 1]} ${today.year}'), findsOneWidget);
    expect(find.text('Long Winter'), findsWidgets);
    expect(find.text('Season 2 · Episode 3'), findsWidgets);
    await tester.tap(find.bySemanticsLabel('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing releases on this day'), findsOneWidget);
  });

  testWidgets('calendar with an empty shelf explains how releases appear', (tester) async {
    await boot(tester);
    await tapTab(tester, 'Calendar');
    expect(find.text('Add series and movies to your shelf and their release dates appear here.'), findsOneWidget);
  });

  testWidgets('finishing a season shows the completion pill', (tester) async {
    final s = await boot(
      tester,
      setup: (s) {
        testShow('t3', title: 'Red Tide', seasons: [3, 3]);
        s.status['t3'] = 'watching';
      },
    );
    await tester.tap(find.text('Red Tide').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Mark season watched'), 200, scrollable: mainScroll());
    await tester.tap(find.text('Mark season watched'));
    await tester.pump();
    expect(find.text('Season 1 complete'), findsOneWidget);
    expect(s.watchedCount(byId('t3')), 3);
    await tester.pump(const Duration(milliseconds: 2400));
    await tester.pumpAndSettle();
    expect(find.text('Season 1 complete'), findsNothing);
  });

  testWidgets('discover and search say so when TMDB is not connected', (tester) async {
    await boot(tester);
    await tapTab(tester, 'Discover');
    expect(find.text('TMDB is not connected'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Search movies, series and people'));
    await tester.pumpAndSettle();
    expect(find.text('Search is not connected'), findsOneWidget);
  });

  testWidgets('profile shows real, empty-aware stats and the edit button', (tester) async {
    await boot(
      tester,
      setup: (s) => s.profile = UserProfile(username: 'maya', displayName: 'Maya Rao', avatar: 0, created: DateTime(2026, 1, 5)),
    );
    await tapTab(tester, 'Profile');
    expect(find.text('Maya Rao'), findsOneWidget);
    expect(find.text('@maya · joined January 2026'), findsOneWidget);
    expect(find.text('Edit profile'), findsOneWidget);
    expect(find.text('No activity yet'), findsOneWidget);
    expect(find.text('Nothing completed yet'), findsOneWidget);
  });

  testWidgets('watchlist button and rating on a movie', (tester) async {
    testShow('m2', kind: Kind.movie, title: 'Glass Orchard', run: 100);
    final s = await boot(tester);
    s.setStatus('m2', 'plan');
    await tapTab(tester, 'Library');
    await tester.tap(find.text('Glass Orchard').first);
    await tester.pumpAndSettle();
    expect(find.text('In your watchlist'), findsWidgets);
    await tester.tap(find.text('In your watchlist').first);
    await tester.pump();
    expect(s.status['m2'], isNull);
    expect(find.text('Removed from watchlist'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.tap(find.bySemanticsLabel('3 stars'));
    await tester.pumpAndSettle();
    expect(s.ratings['m2'], 3);
  });

  testWidgets('profile switches to the light theme', (tester) async {
    final s = await boot(tester);
    await tapTab(tester, 'Profile');
    await tester.scrollUntilVisible(find.text('Light'), 300, scrollable: mainScroll());
    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(s.dark, isFalse);
  });
}
