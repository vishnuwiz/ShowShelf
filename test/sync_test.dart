import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/state.dart';

import 'fake_cloud.dart';
import 'test_shows.dart';

final _maya = UserProfile(username: 'maya', displayName: 'Maya', avatar: 4, created: DateTime(2026, 1, 5));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(remoteShows.clear);
  tearDown(remoteShows.clear);

  test('a new person starts with nothing', () {
    final s = AppState();
    expect(s.status, isEmpty);
    expect(s.watched, isEmpty);
    expect(s.ratings, isEmpty);
    expect(s.reminders, isEmpty);
    expect(s.recents, isEmpty);
    expect(s.profile, isNull);
    expect(s.continueShow, isNull);
    s.dispose();
  });

  test('state round-trips through the cloud format', () {
    testShow('t1');
    testShow('m1', kind: Kind.movie, run: 120);
    final a = AppState()
      ..setRating('m1', 3)
      ..toggleEp('t1', 2, 3)
      ..setStatus('m1', 'completed')
      ..addRecent('night');
    final doc = a.toCloud();
    final b = AppState()..applyCloud(doc);
    expect(b.watched, a.watched);
    expect(b.status, a.status);
    expect(b.ratings, a.ratings);
    expect(b.recents, ['night']);
    expect(b.touched.keys, a.touched.keys);
    a.dispose();
    b.dispose();
  });

  test('titles in the library are saved with it and come back after a restart', () {
    testShow('m550', kind: Kind.movie, title: 'Fight Club', run: 139, cast: ['Edward Norton']);
    final a = AppState()..setStatus('m550', 'completed');
    final doc = a.toCloud();
    remoteShows.clear();
    final b = AppState()..applyCloud(doc);
    expect(b.status['m550'], 'completed');
    expect(byId('m550').title, 'Fight Club');
    expect(byId('m550').castNames, ['Edward Norton']);
    expect(b.libraryShows('completed').single.id, 'm550');
    a.dispose();
    b.dispose();
  });

  test('watch time is counted from real runtimes and undone with the status', () {
    testShow('m1', kind: Kind.movie, run: 120);
    final s = AppState()..setStatus('m1', 'completed');
    expect(s.minutesIn(AppState.monthKey(DateTime.now())), 120);
    s.setStatus('m1', 'plan');
    expect(s.minutesIn(AppState.monthKey(DateTime.now())), 0);
    s.dispose();
  });

  test('restore loads the profile and library from the person\'s own document', () async {
    testShow('t1', title: 'Night Shift');
    final doc = AppState()
      ..setStatus('t1', 'watching')
      ..toggleEp('t1', 1, 1);
    final cloud = FakeCloud({...doc.toCloud(), 'profile': savedProfile()});
    doc.dispose();
    remoteShows.clear();

    final s = AppState(cloud: cloud);
    expect(s.restored, isFalse);
    await s.restore();
    expect(s.restored, isTrue);
    expect(s.profile!.displayName, 'Maya');
    expect(s.profile!.avatar, 1);
    expect(s.status, {'t1': 'watching'});
    expect(s.watched, {'t1-1-1'});
    expect(s.continueShow!.title, 'Night Shift');
    s.dispose();
  });

  test('restore with no saved document leaves the person without a profile', () async {
    final s = AppState(cloud: FakeCloud());
    await s.restore();
    expect(s.restored, isTrue);
    expect(s.profile, isNull);
    expect(s.loadError, isNull);
    s.dispose();
  });

  test('a failed load is reported and never mistaken for "no profile"', () async {
    final s = AppState(cloud: OfflineCloud());
    await s.restore();
    expect(s.restored, isFalse);
    expect(s.loadError, isNotNull);
    s.dispose();
  });

  test('saving a profile writes it to the cloud and keeps it in state', () async {
    final cloud = FakeCloud();
    final s = AppState(cloud: cloud);
    await s.restore();
    await s.saveProfile(_maya);
    expect(s.profile!.username, 'maya');
    expect(cloud.profile!['username'], 'maya');
    expect(cloud.profile!['avatar'], 4);
    s.dispose();
  });

  test('a profile that cannot be saved throws and is not kept', () async {
    final s = AppState(cloud: OfflineCloud());
    await expectLater(s.saveProfile(_maya), throwsException);
    expect(s.profile, isNull);
    s.dispose();
  });
}
