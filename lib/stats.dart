import 'data.dart';
import 'state.dart';

/// One watched episode or film. [when] is null for titles marked before dates were recorded.
class WatchEvent {
  const WatchEvent(this.show, this.minutes, this.when);
  final Show show;
  final int minutes;
  final DateTime? when;
}

/// Watch time in one calendar month.
class MonthTotal {
  const MonthTotal(this.year, this.month, this.minutes);
  final int year, month; // month is 1 to 12
  final int minutes;
}

/// Everything the Stats screen shows, worked out from [WatchEvent]s.
class WatchStats {
  const WatchStats({
    required this.months,
    required this.totalMinutes,
    required this.datedMinutes,
    required this.genres,
    required this.currentStreak,
    required this.longestStreak,
    required this.activeDays,
    required this.weekdayMinutes,
    required this.activity,
    required this.years,
    required this.movieMinutes,
    required this.seriesMinutes,
  });

  /// The last 12 months, oldest first, ending with the current month.
  final List<MonthTotal> months;

  /// All watch time, and the part of it that has a date.
  final int totalMinutes, datedMinutes;

  /// Genre name and its percent of watch time, biggest first (at most 5).
  final List<(String, int)> genres;

  /// Days in a row with something watched. The current streak survives until the end of tomorrow,
  /// so it does not read zero on the day before you have watched anything.
  final int currentStreak, longestStreak;

  /// Distinct days with something watched.
  final int activeDays;

  /// Dated watch time by day of the week, Monday first.
  final List<int> weekdayMinutes;

  /// The last 13 weeks, oldest first, each Monday to Sunday: minutes watched that day, or -1 for a day that has not happened yet.
  final List<List<int>> activity;

  /// Dated watch time by year, oldest first, from the first year with anything dated to this one (at most 5 years).
  final List<(int, int)> years;

  /// All watch time split into films and everything else.
  final int movieMinutes, seriesMinutes;

  int get undatedMinutes => totalMinutes - datedMinutes;
  bool get isEmpty => totalMinutes == 0 && activeDays == 0;
}

/// Every watched episode and completed film on the shelf. [minutesOf] gives an episode's length.
List<WatchEvent> watchEvents(AppState s, int? Function(Show show, int season, int ep) minutesOf) {
  DateTime? at(int? ms) => ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  final out = <WatchEvent>[];
  for (final t in s.library) {
    if (t.isMovie) {
      if (s.status[t.id] == 'completed') out.add(WatchEvent(t, t.run, at(s.watchedAt[t.id])));
      continue;
    }
    for (var se = 1; se <= t.seasons.length; se++) {
      for (var e = 1; e <= t.seasons[se - 1]; e++) {
        final k = epKey(t.id, se, e);
        if (s.watched.contains(k)) out.add(WatchEvent(t, minutesOf(t, se, e) ?? 0, at(s.watchedAt[k])));
      }
    }
  }
  return out;
}

/// Cast members who appear in the most titles being watched or finished, with the number of titles.
List<(String, int)> topActors(AppState s, {int limit = 6}) {
  final count = <String, int>{};
  for (final t in s.library) {
    if (s.status[t.id] != 'completed' && s.status[t.id] != 'watching') continue;
    for (final n in t.castNames.take(5)) {
      count[n] = (count[n] ?? 0) + 1;
    }
  }
  return (count.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(limit).map((e) => (e.key, e.value)).toList();
}

/// Days since 1970 for a calendar date, so consecutive days differ by exactly 1 whatever the clock changes.
int _dayNumber(DateTime d) => DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;

WatchStats computeStats(Iterable<WatchEvent> events, DateTime now) {
  final months = [for (var i = 11; i >= 0; i--) DateTime(now.year, now.month - i)];
  final perMonth = {for (final m in months) m.year * 12 + m.month: 0};
  final days = <int>{};
  final genre = <String, int>{};
  final dayMinutes = <int, int>{};
  final weekdays = List.filled(7, 0);
  final yearMinutes = <int, int>{};
  var total = 0, dated = 0, movieMin = 0;

  for (final e in events) {
    total += e.minutes;
    if (e.show.isMovie) movieMin += e.minutes;
    if (e.show.genre.isNotEmpty) genre[e.show.genre] = (genre[e.show.genre] ?? 0) + e.minutes;
    final w = e.when;
    if (w == null) continue;
    dated += e.minutes;
    final dn = _dayNumber(w);
    days.add(dn);
    dayMinutes[dn] = (dayMinutes[dn] ?? 0) + e.minutes;
    weekdays[w.weekday - 1] += e.minutes;
    yearMinutes[w.year] = (yearMinutes[w.year] ?? 0) + e.minutes;
    final key = w.year * 12 + w.month;
    if (perMonth.containsKey(key)) perMonth[key] = perMonth[key]! + e.minutes;
  }

  var longest = 0, run = 0;
  int? previous;
  for (final d in days.toList()..sort()) {
    run = previous != null && d == previous + 1 ? run + 1 : 1;
    if (run > longest) longest = run;
    previous = d;
  }

  final today = _dayNumber(now);
  var current = 0;
  if (days.contains(today) || days.contains(today - 1)) {
    for (var d = days.contains(today) ? today : today - 1; days.contains(d); d--) {
      current++;
    }
  }

  final thisMonday = today - (now.weekday - 1);
  final activity = [
    for (var wk = 12; wk >= 0; wk--)
      [for (var d = 0; d < 7; d++) thisMonday - wk * 7 + d > today ? -1 : (dayMinutes[thisMonday - wk * 7 + d] ?? 0)],
  ];
  final firstYear = yearMinutes.keys.isEmpty ? now.year : yearMinutes.keys.reduce((a, b) => a < b ? a : b);
  final years = [for (var y = (now.year - 4 > firstYear ? now.year - 4 : firstYear); y <= now.year; y++) (y, yearMinutes[y] ?? 0)];

  final genreMinutes = genre.values.fold(0, (a, b) => a + b);
  final genres = genreMinutes == 0
      ? <(String, int)>[]
      : (genre.entries.where((g) => g.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).map((g) => (g.key, (g.value * 100 / genreMinutes).round())).toList();

  return WatchStats(
    months: [for (final m in months) MonthTotal(m.year, m.month, perMonth[m.year * 12 + m.month]!)],
    totalMinutes: total,
    datedMinutes: dated,
    genres: genres,
    currentStreak: current,
    longestStreak: longest,
    activeDays: days.length,
    weekdayMinutes: weekdays,
    activity: activity,
    years: yearMinutes.isEmpty ? const [] : years,
    movieMinutes: movieMin,
    seriesMinutes: total - movieMin,
  );
}

/// Titles on the shelf by status, in the order the Library tabs list them.
List<(String, String, int)> shelfCounts(AppState s) {
  const order = [('completed', 'Completed'), ('watching', 'Watching'), ('plan', 'Planned'), ('onhold', 'On hold'), ('dropped', 'Dropped')];
  return [for (final (key, label) in order) (key, label, s.status.values.where((v) => v == key).length)];
}

/// How many titles were given 1, 2, 3, 4 and 5 stars.
List<int> ratingCounts(AppState s) {
  final out = List.filled(5, 0);
  for (final r in s.ratings.values) {
    if (r >= 1 && r <= 5) out[r - 1]++;
  }
  return out;
}

/// "45 min", "3.5 h", "12 h".
String fmtMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final h = minutes / 60;
  if (h >= 10) return '${h.round()} h';
  final tenths = (h * 10).round();
  return tenths % 10 == 0 ? '${tenths ~/ 10} h' : '${tenths / 10} h';
}
