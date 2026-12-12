import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../stats.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';

/// Everything about how much and when you watch: total time, streaks, hours per month, a 13-week
/// activity grid, busiest weekday, shelf by status, ratings, films against series, hours per year,
/// genre split and most-watched actors.
/// Dates exist only for things marked watched since the app began recording them, so the charts
/// that need a date fill in from then on.
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, this.now});

  /// Fixed clock for tests. Null means the real time.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final today = now ?? DateTime.now();
    final stats = computeStats(watchEvents(s, Tmdb.instance.minutesOf), today);
    final actors = topActors(s);
    final shelf = shelfCounts(s);
    final ratings = ratingCounts(s);

    return ListView(
      padding: EdgeInsets.only(top: top + 16, bottom: 32),
      children: [
        px(
          Row(
            children: [
              IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              const Expanded(child: H1('Watch stats', size: 24)),
            ],
          ),
        ),
        if (stats.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 32, 20, 0),
            child: Container(
              padding: const EdgeInsets.all(24),
              decoration: cardDeco(c, kRCard),
              child: Column(
                children: [
                  Text('Nothing to show yet', style: hd(20)),
                  const SizedBox(height: 6),
                  Text(
                    'Mark an episode or a film as watched and your months, genres and streaks build up here.',
                    textAlign: TextAlign.center,
                    style: ts(14, color: c.sub, height: 1.4),
                  ),
                  const SizedBox(height: 16),
                  SsButton(
                    label: 'Discover something',
                    onTap: () {
                      s.setTab(1);
                      Navigator.of(context).popUntil((r) => r.isFirst);
                    },
                  ),
                ],
              ),
            ),
          )
        else ...[
          const SizedBox(height: 16),
          px(_Total(stats)),
          const SizedBox(height: 12),
          px(SsButton(label: 'Year in review', secondary: true, onTap: () => openYearReview(context))),
          const SizedBox(height: 12),
          px(
            Row(
              children: [
                Expanded(child: _Tile(icon: I.flame, value: stats.currentStreak, label: 'Current streak')),
                const SizedBox(width: 10),
                Expanded(child: _Tile(icon: I.star, value: stats.longestStreak, label: 'Longest streak')),
              ],
            ),
          ),
          if (stats.activeDays == 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: cardDeco(c, kRCard),
                child: Text(
                  'Months, activity, weekdays and years fill in as you mark things watched from now on. Everything you marked before is counted in the totals, genres and shelf.',
                  style: ts(14, color: c.sub, height: 1.4),
                ),
              ),
            )
          else ...[
            const _Head('Hours per month', trailing: 'Last 12 months'),
            px(_MonthChart(stats.months)),
            const _Head('Activity'),
            px(_Heatmap(stats.activity)),
            _Head('Busiest weekday', trailing: _busiestDay(stats.weekdayMinutes)),
            px(_WeekdayChart(stats.weekdayMinutes)),
          ],
          if (shelf.any((r) => r.$3 > 0)) ...[
            const _Head('Your shelf'),
            px(_ShelfDonut(shelf)),
          ],
          if (ratings.any((n) => n > 0)) ...[
            _Head('How you rate', trailing: 'Most common: ${ratings.lastIndexOf(ratings.reduce(math.max)) + 1} of 5'),
            px(_RatingChart(ratings)),
          ],
          if (stats.totalMinutes > 0) ...[
            const _Head('Series vs movies'),
            px(_SplitBar(series: stats.seriesMinutes, movies: stats.movieMinutes)),
          ],
          if (stats.activeDays > 0) ...[
            _Head('Hours per year', trailing: _yearTrend(stats.years)),
            px(_YearChart(stats.years)),
          ],
          if (stats.genres.isNotEmpty) ...[
            const _Head('Genre split'),
            for (final g in stats.genres)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Semantics(
                  label: '${g.$1}, ${g.$2} percent of watch time',
                  container: true,
      excludeSemantics: true,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(g.$1, style: ts(14, w: FontWeight.w500))),
                          Text('${g.$2}%', style: ts(14, w: FontWeight.w500, color: c.sub, tab: true)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Bar(value: g.$2 / stats.genres.first.$2),
                    ],
                  ),
                ),
              ),
          ],
          if (actors.isNotEmpty) ...[
            const _Head('Most-watched actors'),
            HRow(arrows: false, 
              children: [
                for (final (i, a) in actors.indexed)
                  SizedBox(
                    width: 92,
                    child: Column(
                      children: [
                        Avatar(a.$1, color: hsl(i * 70 + 200, 35, 32)),
                        const SizedBox(height: 8),
                        Text(a.$1, textAlign: TextAlign.center, style: ts(13, w: FontWeight.w600, height: 1.25)),
                        const SizedBox(height: 2),
                        Text('${a.$2} ${a.$2 == 1 ? 'title' : 'titles'}', style: ts(12, color: c.sub)),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          if (stats.undatedMinutes > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Text(
                '${fmtMinutes(stats.undatedMinutes)} of your watch time was marked before dates were recorded. '
                'It counts in genres and totals, but not in months, activity, weekdays or streaks.',
                style: ts(12, color: c.sub, height: 1.4),
              ),
            ),
        ],
      ],
    );
  }
}

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _fullDays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String _busiestDay(List<int> minutes) {
  final peak = minutes.reduce(math.max);
  return peak == 0 ? '' : _fullDays[minutes.lastIndexOf(peak)];
}

String _yearTrend(List<(int, int)> years) {
  if (years.length < 2) return 'So far';
  final a = years[years.length - 2].$2, b = years.last.$2;
  return b > a ? 'Up on last year' : (b < a ? 'Down on last year' : 'Same as last year');
}

/// Section heading with an optional note on the right.
class _Head extends StatelessWidget {
  const _Head(this.title, {this.trailing = ''});
  final String title, trailing;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: Text(title, style: hd(20))),
          if (trailing.isNotEmpty) Text(trailing, style: ts(13, color: c.sub)),
        ],
      ),
    );
  }
}

/// A chart card with one spoken summary instead of its many small parts.
class _Chart extends StatelessWidget {
  const _Chart({required this.summary, required this.child});
  final String summary;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Semantics(
      label: summary,
      container: true,
      excludeSemantics: true,
      child: Container(padding: const EdgeInsets.fromLTRB(16, 16, 16, 14), decoration: cardDeco(c, kRCard), child: child),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total(this.stats);
  final WatchStats stats;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final detail = stats.activeDays == 0 ? 'Dates are recorded from now on' : '${stats.activeDays} ${stats.activeDays == 1 ? 'day' : 'days'} with something watched';
    return Semantics(
      label: 'Total watch time ${fmtMinutes(stats.totalMinutes)}. $detail.',
      container: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRHero),
          border: Border.all(color: c.isDark ? c.line : c.cardEdge),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [c.accentInk.withValues(alpha: c.isDark ? .18 : .14), c.card],
            stops: const [0, .8],
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Total watch time', style: ts(14, color: c.sub)),
            const SizedBox(height: 4),
            Text(fmtMinutes(stats.totalMinutes), style: ts(44, w: FontWeight.w800, ls: -.03, height: 1.1, color: c.accentInk, tab: true)),
            const SizedBox(height: 6),
            Text(detail, style: ts(14, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.value, required this.label});
  final String icon, label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final unit = value == 1 ? 'day' : 'days';
    return Semantics(
      label: '$label, $value $unit',
      container: true,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDeco(c, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentInk.withValues(alpha: .16)),
              child: Ic(icon, size: 18, color: c.accentInk),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text('$value', style: ts(30, w: FontWeight.w700, ls: -.03, height: 1, tab: true)),
                const SizedBox(width: 6),
                Text(unit, style: ts(14, w: FontWeight.w500, color: c.sub)),
              ],
            ),
            const SizedBox(height: 4),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w500, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

/// Bars for [values], the tallest in the bright colour and the rest dimmed. [labels] sit under them.
class _Bars extends StatelessWidget {
  const _Bars({required this.values, required this.labels, required this.height});
  final List<int> values;
  final List<String> labels;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final peak = values.fold(0, math.max);
    final hi = peak == 0 ? -1 : values.lastIndexOf(peak);
    return Column(
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < values.length; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Container(
                      height: peak == 0 ? 4 : (values[i] / peak * height).clamp(4.0, height),
                      decoration: BoxDecoration(
                        color: i == hi ? c.accentInk : (values[i] == 0 ? c.line : c.accentInk.withValues(alpha: .42)),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < labels.length; i++)
              Expanded(
                child: Text(
                  labels[i],
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: ts(12, w: i == hi ? FontWeight.w700 : FontWeight.w500, color: i == hi ? c.accentInk : c.sub),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _MonthChart extends StatelessWidget {
  const _MonthChart(this.months);
  final List<MonthTotal> months;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final peak = months.fold(0, (a, m) => m.minutes > a ? m.minutes : a);
    final busiest = peak == 0 ? null : months.lastWhere((m) => m.minutes == peak);
    return _Chart(
      summary: busiest == null
          ? 'Watch time per month for the last 12 months. Nothing yet.'
          : 'Watch time per month for the last 12 months. Busiest: ${monthNames[busiest.month - 1]} ${busiest.year}, ${fmtMinutes(busiest.minutes)}.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Busiest month', style: ts(12, color: c.sub)),
                    Text(busiest == null ? 'None yet' : '${monthNames[busiest.month - 1].substring(0, 3)} ${busiest.year}', style: ts(15, w: FontWeight.w600)),
                  ],
                ),
              ),
              if (busiest != null) Text(fmtMinutes(busiest.minutes), style: ts(22, w: FontWeight.w800, color: c.accentInk, tab: true)),
            ],
          ),
          const SizedBox(height: 16),
          _Bars(values: [for (final m in months) m.minutes], labels: [for (final m in months) monthNames[m.month - 1].substring(0, 1)], height: 120),
        ],
      ),
    );
  }
}

class _WeekdayChart extends StatelessWidget {
  const _WeekdayChart(this.minutes);
  final List<int> minutes;

  @override
  Widget build(BuildContext context) {
    final day = _busiestDay(minutes);
    return _Chart(
      summary: day.isEmpty ? 'Watch time by weekday. Nothing yet.' : 'Watch time by weekday. Busiest: $day, ${fmtMinutes(minutes.reduce(math.max))}.',
      child: _Bars(values: minutes, labels: _days, height: 110),
    );
  }
}

/// Thirteen weeks of days, brighter for more watch time.
class _Heatmap extends StatelessWidget {
  const _Heatmap(this.weeks);
  final List<List<int>> weeks;

  Color _level(Ss c, int minutes, int peak) {
    if (minutes <= 0) return c.line;
    final step = (minutes / peak * 4).ceil().clamp(1, 4);
    return c.accentInk.withValues(alpha: .22 + step * .195);
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final peak = weeks.expand((w) => w).fold(0, math.max);
    final active = weeks.expand((w) => w).where((m) => m > 0).length;
    Widget swatch(Color color) => Container(width: 10, height: 10, margin: const EdgeInsets.only(left: 3), decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)));
    return _Chart(
      summary: 'Activity over the last 13 weeks: $active days with something watched.',
      child: Column(
        children: [
          Row(
            children: [
              for (final w in weeks)
                Expanded(
                  child: Column(
                    children: [
                      for (final m in w)
                        Padding(
                          padding: const EdgeInsets.all(2),
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: m < 0 ? const SizedBox.shrink() : DecoratedBox(decoration: BoxDecoration(color: _level(c, m, peak), borderRadius: BorderRadius.circular(5))),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Text('Last 13 weeks', style: ts(12, color: c.sub))),
              Text('Less', style: ts(12, color: c.sub)),
              const SizedBox(width: 4),
              swatch(c.line),
              for (var i = 1; i <= 4; i++) swatch(_level(c, i, 4)),
              const SizedBox(width: 6),
              Text('More', style: ts(12, color: c.sub)),
            ],
          ),
        ],
      ),
    );
  }
}

class _ShelfDonut extends StatelessWidget {
  const _ShelfDonut(this.rows);
  final List<(String, String, int)> rows;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final total = rows.fold(0, (a, r) => a + r.$3);
    final colors = [c.accentInk, c.accentInk.withValues(alpha: .72), c.accentInk.withValues(alpha: .48), c.accentInk.withValues(alpha: .28), c.sub.withValues(alpha: .55)];
    return _Chart(
      summary: 'Your shelf, $total titles: ${[for (final r in rows) if (r.$3 > 0) '${r.$3} ${r.$2.toLowerCase()}'].join(', ')}.',
      child: Row(
        children: [
          SizedBox(
            width: 128,
            height: 128,
            child: CustomPaint(
              painter: _DonutPainter([for (final r in rows) r.$3], colors, c.line),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$total', style: ts(26, w: FontWeight.w800, tab: true, height: 1.1)),
                    Text(total == 1 ? 'title' : 'titles', style: ts(12, color: c.sub)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              children: [
                for (final (i, r) in rows.indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: colors[i])),
                        const SizedBox(width: 10),
                        Expanded(child: Text(r.$2, style: ts(14, color: c.sub))),
                        Text('${r.$3}', style: ts(14, w: FontWeight.w700, tab: true)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.values, this.colors, this.track);
  final List<int> values;
  final List<Color> colors;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    final total = values.fold(0, (a, b) => a + b);
    if (total == 0) return;
    final gap = values.where((v) => v > 0).length > 1 ? .05 : 0.0;
    var start = -math.pi / 2;
    for (var i = 0; i < values.length; i++) {
      if (values[i] == 0) continue;
      final sweep = values[i] / total * math.pi * 2;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, .01),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.butt
          ..color = colors[i],
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.values != values || old.track != track;
}

class _RatingChart extends StatelessWidget {
  const _RatingChart(this.counts);
  final List<int> counts;

  @override
  Widget build(BuildContext context) {
    final rated = counts.fold(0, (a, b) => a + b);
    return _Chart(
      summary: 'How you rate, $rated rated titles: ${[for (var i = 0; i < counts.length; i++) '${counts[i]} at ${i + 1} stars'].join(', ')}.',
      child: _Bars(values: counts, labels: ['1', '2', '3', '4', '5'], height: 110),
    );
  }
}

class _SplitBar extends StatelessWidget {
  const _SplitBar({required this.series, required this.movies});
  final int series, movies;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final total = series + movies;
    final seriesPct = total == 0 ? 0 : (series * 100 / total).round();
    Widget side(String hours, String label, CrossAxisAlignment align) => Column(
      crossAxisAlignment: align,
      children: [
        Text(hours, style: ts(22, w: FontWeight.w800, tab: true)),
        Text(label, style: ts(13, color: c.sub)),
      ],
    );
    return _Chart(
      summary: 'Series ${fmtMinutes(series)}, $seriesPct percent. Movies ${fmtMinutes(movies)}, ${100 - seriesPct} percent.',
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 16,
              child: Row(
                children: [
                  if (series > 0) Expanded(flex: series, child: ColoredBox(color: c.accentInk)),
                  if (series > 0 && movies > 0) const SizedBox(width: 3),
                  if (movies > 0) Expanded(flex: movies, child: ColoredBox(color: c.accentInk.withValues(alpha: .42))),
                  if (total == 0) Expanded(child: ColoredBox(color: c.line)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              side(fmtMinutes(series), 'Series · $seriesPct%', CrossAxisAlignment.start),
              side(fmtMinutes(movies), 'Movies · ${100 - seriesPct}%', CrossAxisAlignment.end),
            ],
          ),
        ],
      ),
    );
  }
}

class _YearChart extends StatelessWidget {
  const _YearChart(this.years);
  final List<(int, int)> years;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return _Chart(
      summary: 'Watch time per year: ${[for (final y in years) '${y.$1}, ${fmtMinutes(y.$2)}'].join('; ')}.',
      child: Column(
        children: [
          SizedBox(
            height: 130,
            width: double.infinity,
            child: CustomPaint(painter: _LinePainter([for (final y in years) y.$2], c.accentInk, c.line)),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, y) in years.indexed)
                Expanded(
                  child: Text(
                    '${y.$1}',
                    textAlign: TextAlign.center,
                    style: ts(12, w: i == years.length - 1 ? FontWeight.w700 : FontWeight.w500, color: i == years.length - 1 ? c.accentInk : c.sub),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A line with a filled area under it and a dot per value, spaced like equal columns.
class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color, this.grid);
  final List<int> values;
  final Color color;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty) return;
    final peak = math.max(values.reduce(math.max), 1);
    const pad = 10.0;
    final h = size.height - pad * 2;
    final step = size.width / values.length;
    final pts = [for (var i = 0; i < values.length; i++) Offset(step * (i + .5), pad + h - values[i] / peak * h)];
    canvas.drawLine(Offset(0, size.height - 1), Offset(size.width, size.height - 1), Paint()..color = grid);
    if (pts.length > 1) {
      final line = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (final p in pts.skip(1)) {
        line.lineTo(p.dx, p.dy);
      }
      final area = Path.from(line)
        ..lineTo(pts.last.dx, size.height)
        ..lineTo(pts.first.dx, size.height)
        ..close();
      canvas.drawPath(area, Paint()..color = color.withValues(alpha: .14));
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..color = color,
      );
    }
    for (final (i, p) in pts.indexed) {
      final last = i == pts.length - 1;
      canvas.drawCircle(p, last ? 6 : 4, Paint()..color = last ? color : grid);
      if (!last) canvas.drawCircle(p, 4, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.values != values || old.color != color;
}
