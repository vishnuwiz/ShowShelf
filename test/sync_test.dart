import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/cloud_store.dart';
import 'package:showshelf/state.dart';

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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('state round-trips through the cloud format', () {
    final a = AppState(loadHome: false)
      ..setRating('dune2', 3)
      ..toggleEp('severance', 2, 4)
      ..setStatus('dune2', 'completed');
    final b = AppState(loadHome: false);
    b.applyCloud(a.toCloud());
    expect(b.watched, a.watched);
    expect(b.status, a.status);
    expect(b.ratings, a.ratings);
    expect(b.reminders, a.reminders);
    expect(b.recents, a.recents);
    a.dispose();
    b.dispose();
  });

  test('restore replaces local data with the saved document', () async {
    final cloud = FakeCloud({
      'v': 1,
      'dark': false,
      'status': {'blade': 'plan'},
      'ratings': {'blade': 5},
      'watched': {
        'severance': ['1-1'],
      },
      'reminders': <String>[],
      'recents': ['Spy x Family'],
    });
    final s = AppState(loadHome: false, cloud: cloud);
    await s.restore();
    expect(s.dark, isFalse);
    expect(s.status, {'blade': 'plan'});
    expect(s.ratings, {'blade': 5});
    expect(s.watched, {'severance-1-1'});
    expect(s.recents, ['Spy x Family']);
    s.dispose();
  });

  test('restore ignores ids from the old fictional catalogue', () async {
    final cloud = FakeCloud({
      'v': 1,
      'status': {'harbor': 'watching', 'blade': 'plan'},
      'ratings': {'neon': 4, 'blade': 3},
      'watched': {
        'harbor': ['1-1', '1-2'],
        'severance': ['1-1'],
      },
    });
    final s = AppState(loadHome: false, cloud: cloud);
    await s.restore();
    expect(s.status, {'blade': 'plan'});
    expect(s.ratings, {'blade': 3});
    expect(s.watched, {'severance-1-1'});
    s.dispose();
  });

  testWidgets('a burst of changes is saved once, after a short pause', (tester) async {
    final cloud = FakeCloud();
    final s = AppState(loadHome: false, cloud: cloud);
    await s.restore();
    s
      ..setRating('dune2', 4)
      ..setRating('blade', 2);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(cloud.saves, 0);
    await tester.pump(const Duration(milliseconds: 700));
    expect(cloud.saves, 1);
    expect(cloud.doc!['ratings'], containsPair('blade', 2));
    s.dispose();
  });
}
