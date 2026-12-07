import 'package:flutter_test/flutter_test.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/state.dart';
import 'package:showshelf/stats.dart';

const _drama = Show(id: 'a', kind: Kind.movie, title: 'A', pt: 'A', year: 2020, genre: 'Drama', r: 0, h: 0, v: 0, dir: '', syn: '', run: 100);
const _comedy = Show(id: 'b', kind: Kind.movie, title: 'B', pt: 'B', year: 2020, genre: 'Comedy', r: 0, h: 0, v: 0, dir: '', syn: '', run: 100);

WatchEvent ev(Show s, int minutes, DateTime? when) => WatchEvent(s, minutes, when);

void main() {
  final now = DateTime(2026, 12, 7, 20);

  test('months: twelve of them, oldest first, ending with this month', () {
    final st = computeStats([ev(_drama, 120, DateTime(2026, 12, 1)), ev(_drama, 60, DateTime(2026, 12, 5)), ev(_drama, 30, DateTime(2026, 1, 3))], now);
    expect(st.months, hasLength(12));
    expect((st.months.first.year, st.months.first.month), (2026, 1));
    expect((st.months.last.year, st.months.last.month), (2026, 12));
    expect(st.months.last.minutes, 180);
    expect(st.months.first.minutes, 30);
  });

  test('months older than a year are in the total but not on the chart', () {
    final st = computeStats([ev(_drama, 50, DateTime(2024, 5, 1))], now);
    expect(st.months.every((m) => m.minutes == 0), isTrue);
    expect(st.totalMinutes, 50);
  });

  test('genre split is by watch time and rounds to percent of the total', () {
    final st = computeStats([ev(_drama, 150, null), ev(_comedy, 50, null)], now);
    expect(st.genres, [('Drama', 75), ('Comedy', 25)]);
  });

  test('streaks count consecutive days and survive until the end of tomorrow', () {
    final days = [DateTime(2026, 12, 5), DateTime(2026, 12, 6), DateTime(2026, 12, 4), DateTime(2026, 11, 1), DateTime(2026, 11, 2)];
    final st = computeStats([for (final d in days) ev(_drama, 10, d)], now);
    expect(st.longestStreak, 3);
    expect(st.currentStreak, 3); // last watched yesterday
    expect(st.activeDays, 5);
    expect(computeStats([ev(_drama, 10, DateTime(2026, 12, 7, 1))], now).currentStreak, 1);
    expect(computeStats([ev(_drama, 10, DateTime(2026, 12, 4))], now).currentStreak, 0); // broken
  });

  test('several things on one day are one day', () {
    final st = computeStats([ev(_drama, 10, DateTime(2026, 12, 6, 9)), ev(_drama, 10, DateTime(2026, 12, 6, 23))], now);
    expect(st.activeDays, 1);
    expect(st.longestStreak, 1);
  });

  test('undated watch time counts in totals only', () {
    final st = computeStats([ev(_drama, 90, null), ev(_drama, 30, DateTime(2026, 12, 7))], now);
    expect(st.totalMinutes, 120);
    expect(st.undatedMinutes, 90);
    expect(st.activeDays, 1);
    expect(st.isEmpty, isFalse);
    expect(computeStats(const [], now).isEmpty, isTrue);
  });

  test('fmtMinutes', () {
    expect(fmtMinutes(45), '45 min');
    expect(fmtMinutes(120), '2 h');
    expect(fmtMinutes(210), '3.5 h');
    expect(fmtMinutes(720), '12 h');
  });

  test('watchedAt is stamped when marked and cleared when unmarked, and survives the cloud', () {
    remoteShows['a'] = _drama;
    addTearDown(remoteShows.clear);
    final s = AppState()..setStatus('a', 'completed');
    addTearDown(s.dispose);
    expect(s.watchedAt['a'], isNotNull);
    final doc = s.toCloud();
    final b = AppState()..applyCloud(doc);
    addTearDown(b.dispose);
    expect(b.watchedAt['a'], s.watchedAt['a']);
    s.setStatus('a', 'plan');
    expect(s.watchedAt.containsKey('a'), isFalse);
  });
}
