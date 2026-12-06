import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/cloud_store.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/state.dart';

import 'fakes.dart';

class FakeCloud implements CloudStore {
  FakeCloud([this.doc]);

  Map<String, dynamic>? doc;
  int saves = 0;

  @override
  Future<Map<String, dynamic>?> load() async => doc;

  @override
  Future<void> save(Map<String, dynamic> data) async {
    doc = data;
    saves++;
  }

  @override
  Future<void> delete() async {
    doc = null;
    deleted = true;
  }

  bool deleted = false;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    remoteShows
      ..clear()
      ..[alphaMovie.id] = alphaMovie
      ..[betaSeries.id] = betaSeries;
  });
  tearDown(remoteShows.clear);

  test('a new library starts empty', () {
    final s = AppState();
    expect(s.status, isEmpty);
    expect(s.watched, isEmpty);
    expect(s.ratings, isEmpty);
    expect(s.reminders, isEmpty);
    expect(s.recents, isEmpty);
    expect(s.current, isNull);
    expect(s.loading, isFalse); // nothing to load without a cloud
    final online = AppState(cloud: FakeCloud());
    expect(online.loading, isTrue);
    s.dispose();
    online.dispose();
  });

  test('state round-trips through the cloud format', () {
    final a = AppState()
      ..setRating('m100', 3)
      ..toggleEp('t200', 2, 1)
      ..setStatus('m100', 'completed')
      ..addRecent('beta');
    final b = AppState();
    b.applyCloud(a.toCloud());
    expect(b.watched, a.watched);
    expect(b.status, a.status);
    expect(b.ratings, a.ratings);
    expect(b.reminders, a.reminders);
    expect(b.recents, a.recents);
    expect(b.touched, a.touched);
    a.dispose();
    b.dispose();
  });

  test('searched titles in the library survive the cloud round trip', () {
    remoteShows['m550'] = const Show(
      id: 'm550',
      kind: Kind.movie,
      title: 'Fight Club',
      pt: 'Fight Club',
      year: 1999,
      genre: 'Drama',
      r: 8.4,
      h: 0,
      v: 0,
      castNames: ['Edward Norton'],
      dir: 'David Fincher',
      syn: '',
      run: 139,
      poster: 'https://image.tmdb.org/t/p/w500/x.jpg',
      detailed: true,
    );
    final a = AppState()..setStatus('m550', 'completed');
    final doc = a.toCloud();
    remoteShows.clear();
    final b = AppState()..applyCloud(doc);
    expect(b.status['m550'], 'completed');
    expect(byId('m550').title, 'Fight Club');
    expect(byId('m550').castNames, ['Edward Norton']);
    a.dispose();
    b.dispose();
  });

  test('restore replaces local data with the saved document', () async {
    remoteShows.clear();
    final cloud = FakeCloud({...savedLibrary(), 'dark': false, 'ratings': {'m100': 5}, 'recents': ['beta']});
    final s = AppState(cloud: cloud);
    await s.restore();
    expect(s.loading, isFalse);
    expect(s.dark, isFalse);
    expect(s.status, {'t200': 'watching', 'm100': 'plan'});
    expect(s.ratings, {'m100': 5});
    expect(s.watched, hasLength(4));
    expect(s.recents, ['beta']);
    expect(s.current?.id, 't200');
    expect(s.nextEp(byId('t200')), (s: 2, e: 2));
    s.dispose();
  });

  test('restore ignores ids that have no saved TMDB data', () async {
    remoteShows.clear();
    final doc = savedLibrary();
    doc['status'] = {'harbor': 'watching', 'm100': 'plan'};
    doc['ratings'] = {'neon': 4, 'm100': 3};
    doc['watched'] = {
      'harbor': ['1-1', '1-2'],
      't200': ['1-1'],
    };
    final s = AppState(cloud: FakeCloud(doc));
    await s.restore();
    expect(s.status, {'m100': 'plan'});
    expect(s.ratings, {'m100': 3});
    expect(s.watched, {'t200-1-1'});
    s.dispose();
  });

  test('the library is ordered by the most recent change', () {
    final s = AppState()
      ..setStatus('t200', 'watching')
      ..setStatus('m100', 'plan');
    s.touched['t200'] = 1;
    s.touched['m100'] = 2;
    expect(s.library.map((t) => t.id), ['m100', 't200']);
    s.dispose();
  });

  testWidgets('a burst of changes is saved once, after a short pause', (tester) async {
    final cloud = FakeCloud();
    final s = AppState(cloud: cloud);
    await s.restore();
    s
      ..setRating('m100', 4)
      ..setRating('t200', 2);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(cloud.saves, 0);
    await tester.pump(const Duration(milliseconds: 700));
    expect(cloud.saves, 1);
    expect(cloud.doc!['ratings'], containsPair('t200', 2));
    s.dispose();
  });
}
