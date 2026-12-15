import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/state.dart';
import 'package:showshelf/tmdb.dart';
import 'package:showshelf/ui/kit.dart';

import 'fakes.dart';

const tess = Profile(username: 'tester', displayName: 'Tess', avatar: 2);

Finder scroller() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

/// Starts the app, goes to Profile and opens Settings through its "All settings" row.
Future<AppState> openSettings(WidgetTester tester, {AppState? state, ProfileStore? profiles}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  remoteShows.clear();
  addTearDown(remoteShows.clear);
  final before = Tmdb.instance;
  Tmdb.instance = fakeTmdb();
  addTearDown(() => Tmdb.instance = before);
  final s = state ?? AppState();
  addTearDown(s.dispose);
  await tester.pumpWidget(ShowShelfApp(state: s, profile: tess, profiles: profiles));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Profile').last);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Settings'), 300, scrollable: scroller());
  await tester.ensureVisible(find.text('Settings'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Settings'));
  await tester.pumpAndSettle();
  return s;
}

void main() {
  setUpAll(() => Haptics.enabled = false);
  tearDownAll(() => Haptics.enabled = true);

  testWidgets('Profile opens Settings, which lists appearance and data', (tester) async {
    await openSettings(tester);
    expect(find.text('Look and feel'), findsOneWidget);
    expect(find.text('Appearance & motion'), findsOneWidget);
    expect(find.text('Data & sync'), findsOneWidget);
    expect(find.text('Saved on this device only'), findsOneWidget); // no online copy in this test
    expect(find.text('Edit profile'), findsNothing); // no profile store, so nothing to edit
  });

  testWidgets('Settings offers Edit profile when the profile can be saved', (tester) async {
    await openSettings(tester, profiles: FakeProfiles.ready());
    expect(find.text('Edit profile'), findsOneWidget);
    expect(find.text('Tess'), findsOneWidget);
    expect(find.text('@tester'), findsOneWidget);
  });

  testWidgets('Appearance & motion changes the same theme and haptics values as Profile', (tester) async {
    final s = await openSettings(tester);
    await tester.tap(find.text('Appearance & motion'));
    await tester.pumpAndSettle();
    expect(find.text('Reduce motion'), findsOneWidget);

    await tester.tap(find.text('Light'));
    await tester.pumpAndSettle();
    expect(s.dark, isFalse);
    expect(s.toCloud()['dark'], isFalse);

    expect(s.haptics, isTrue);
    await tester.tap(find.byType(SsSwitch));
    await tester.pumpAndSettle();
    expect(s.haptics, isFalse);
    expect(s.toCloud()['haptics'], isFalse);
    Haptics.on = true; // static, so put it back for the other tests
  });

  testWidgets('Data & sync shows the state of the online copy and saves on request', (tester) async {
    final s = AppState(cloud: NullCloud());
    await s.restore();
    await s.flush(); // restore uploads a first copy for a new account; let that finish
    await openSettings(tester, state: s);
    expect(find.text('All changes synced'), findsOneWidget); // the Settings row

    await tester.tap(find.text('Data & sync'));
    await tester.pumpAndSettle();
    expect(find.text('Your shelf is saved to your account.'), findsOneWidget);

    s.setHaptics(false); // a change that has not been saved yet
    await tester.pump();
    expect(find.text('Changes waiting to sync'), findsOneWidget);

    await tester.tap(find.text('Sync now'));
    await tester.pumpAndSettle();
    expect(s.hasUnsaved, isFalse);
    expect(find.text('All changes synced'), findsOneWidget);
    expect(find.text('Synced just now'), findsOneWidget);
    Haptics.on = true;
  });

  testWidgets('Appearance and Region are two tiles of the same size side by side', (tester) async {
    await openSettings(tester);
    await tester.scrollUntilVisible(find.text('Region'), 200, scrollable: scroller());
    final appearance = find.ancestor(of: find.text('Appearance & motion'), matching: find.byType(Container)).first;
    final region = find.ancestor(of: find.text('Region'), matching: find.byType(Container)).first;
    final a = tester.getRect(appearance), r = tester.getRect(region);
    expect(r.left, greaterThan(a.right)); // side by side, not stacked
    expect(r.height, a.height); // the tiles stretch to one height
    expect(a.width, closeTo(r.width, 1));
    expect(find.text('Dark'), findsOneWidget); // the current value sits on the tile
    expect(find.text('US'), findsOneWidget);
    final detail = find.text('United States, from your device');
    expect(detail, findsOneWidget);
    expect(tester.getSize(detail).height, lessThan(34)); // at most two lines at 12px
    expect(tester.getTopLeft(detail).dy, greaterThan(tester.getTopLeft(find.text('Region')).dy)); // below the title
  });

  testWidgets('the profile card shows the name, the handle under it, and an Edit profile pill', (tester) async {
    await openSettings(tester, profiles: FakeProfiles.ready());
    final name = find.text('Tess');
    final handle = find.text('@tester');
    final edit = find.text('Edit profile');
    expect(name, findsOneWidget);
    expect(handle, findsOneWidget);
    expect(edit, findsOneWidget);
    expect(tester.getTopLeft(handle).dy, greaterThan(tester.getTopLeft(name).dy));
    expect(tester.getTopLeft(edit).dx, greaterThan(tester.getTopRight(name).dx)); // the pill is to the right
    expect(tester.getSize(find.bySemanticsLabel('Your avatar')).width, 56);
  });

  testWidgets('section labels are plain text headings, and every section is still there', (tester) async {
    await openSettings(tester);
    for (final label in ['Look and feel', 'Data']) {
      await tester.scrollUntilVisible(find.text(label), 200, scrollable: scroller());
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byType(SectionLabel), findsWidgets);
  });
}
