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

  test('weekday totals, 13 weeks of activity, years and the film/series split', () {
    // now is Monday 7 December 2026
    final st = computeStats([
      ev(_drama, 100, DateTime(2026, 12, 7)), // Monday, today
      ev(_drama, 40, DateTime(2026, 12, 5)), // Saturday
      ev(_comedy, 60, DateTime(2025, 6, 1)), // Sunday, last year
      ev(_drama, 25, null),
    ], now);
    expect(st.weekdayMinutes, [100, 0, 0, 0, 0, 40, 60]);
    expect(st.activity, hasLength(13));
    expect(st.activity.every((w) => w.length == 7), isTrue);
    expect(st.activity.last, [100, -1, -1, -1, -1, -1, -1]); // this week: Monday done, the rest still to come
    expect(st.activity[11][5], 40); // Saturday 5 December
    expect(st.years, [(2025, 60), (2026, 140)]);
    expect(st.movieMinutes, 225); // the fixtures are both films
    expect(st.seriesMinutes, 0);
    expect(computeStats(const [], now).years, isEmpty);
  });

  test('shelf counts follow the library tabs and ratings are counted per star', () {
    final s = AppState();
    addTearDown(s.dispose);
    s.status.addAll({'a': 'completed', 'b': 'completed', 'c': 'plan', 'd': 'dropped'});
    s.ratings.addAll({'a': 5, 'b': 5, 'c': 2});
    expect(shelfCounts(s).map((r) => r.$3), [2, 0, 1, 0, 1]);
    expect(ratingCounts(s), [0, 1, 0, 0, 2]);
  });

  group('year in review', () {
    const show = Show(id: 't1', kind: Kind.series, title: 'Long Show', pt: 'L', year: 2020, genre: 'Drama', r: 0, h: 0, v: 0, dir: '', syn: '', castNames: ['Ann', 'Bob']);
    const film = Show(id: 'm1', kind: Kind.movie, title: 'Film', pt: 'F', year: 2020, genre: 'Comedy', r: 0, h: 0, v: 0, dir: '', syn: '', run: 100, castNames: ['Ann']);

    test('counts only the chosen year and finds the highlights', () {
      final events = [
        ev(show, 50, DateTime(2025, 3, 1)),
        ev(show, 50, DateTime(2025, 3, 2)),
        ev(show, 50, DateTime(2025, 3, 3)),
        ev(film, 100, DateTime(2025, 7, 9)),
        ev(film, 100, DateTime(2024, 5, 5)), // another year
        ev(film, 100, null), // undated: in no year
      ];
      expect(reviewYears(events), [2025, 2024]);
      final r = yearReview(events, 2025);
      expect(r.minutes, 250);
      expect(r.titles, 2);
      expect(r.films, 1);
      expect(r.episodes, 3);
      expect(r.longestStreak, 3);
      expect(r.topTitle, 'Long Show');
      expect(r.topGenre, 'Drama');
      expect(r.topActor, 'Ann'); // in both titles
      expect(r.busiestMonth, 3);
      expect(r.summary(), contains('My 2025 on ShowShelf'));
      expect(r.summary(), contains('Busiest month: March'));
    });

    test('an empty year, and one title is not enough for a top actor', () {
      expect(yearReview([ev(show, 50, DateTime(2024, 1, 1))], 2025).isEmpty, isTrue);
      final one = yearReview([ev(show, 50, DateTime(2025, 1, 1))], 2025);
      expect(one.topActor, isNull);
      expect(one.titles, 1);
    });
  });
}
