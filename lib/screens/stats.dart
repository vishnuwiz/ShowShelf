import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../state.dart';
import '../stats.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';

/// Watch time per month for the last year, genre split by watch time, and day streaks.
/// Dates exist only for things marked watched since the app began recording them.
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key, this.now});

  /// Fixed clock for tests. Null means the real time.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final stats = computeStats(watchEvents(s, Tmdb.instance.minutesOf), now ?? DateTime.now());
    final actors = topActors(s);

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
          const SizedBox(height: 20),
          px(
            Row(
              children: [
                Expanded(child: _Tile(value: '${stats.currentStreak}', unit: stats.currentStreak == 1 ? 'day' : 'days', label: 'Current streak')),
                const SizedBox(width: 10),
                Expanded(child: _Tile(value: '${stats.longestStreak}', unit: stats.longestStreak == 1 ? 'day' : 'days', label: 'Longest streak')),
              ],
            ),
          ),
          const H2('Hours per month'),
          _MonthChart(stats.months),
          if (stats.genres.isNotEmpty) ...[
            const H2('Genre split'),
            for (final g in stats.genres)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Semantics(
                  label: '${g.$1}, ${g.$2} percent of watch time',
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
                      Bar(value: g.$2 / 100),
                    ],
                  ),
                ),
              ),
          ],
          if (actors.isNotEmpty) ...[
            const H2('Most-watched actors'),
            HRow(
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
                'It counts in genres and totals, but not in months or streaks.',
                style: ts(12, color: c.sub, height: 1.4),
              ),
            ),
        ],
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.unit, required this.label});
  final String value, unit, label;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Semantics(
      label: '$label, $value $unit',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: cardDeco(c, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(value, style: ts(30, w: FontWeight.w700, ls: -.03, height: 1, tab: true)),
                const SizedBox(width: 6),
                Text(unit, style: ts(14, w: FontWeight.w500, color: c.sub)),
              ],
            ),
            const SizedBox(height: 6),
            Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w500, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

/// Twelve bars, one per month, with the busiest month's hours on top of it.
class _MonthChart extends StatelessWidget {
  const _MonthChart(this.months);
  final List<MonthTotal> months;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final peak = months.fold(0, (a, m) => m.minutes > a ? m.minutes : a);
    final busiest = peak == 0 ? null : months.lastWhere((m) => m.minutes == peak);
    final summary = busiest == null
        ? 'No watch time in the last 12 months.'
        : 'Watch time per month for the last 12 months. Busiest: ${monthNames[busiest.month - 1]} ${busiest.year}, ${fmtMinutes(busiest.minutes)}.';
    const chartH = 120.0;
    return px(
      Semantics(
        label: summary,
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
          decoration: cardDeco(c, kRCard),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: chartH + 20,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final m in months)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (m == busiest)
                                Text(fmtMinutes(m.minutes), maxLines: 1, style: ts(10, w: FontWeight.w600, color: c.sub, tab: true)),
                              const SizedBox(height: 4),
                              Container(
                                height: peak == 0 ? 3 : (m.minutes / peak * chartH).clamp(3.0, chartH),
                                decoration: BoxDecoration(
                                  color: m.minutes == 0 ? c.line : c.accentInk,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final m in months)
                    Expanded(
                      child: Text(monthNames[m.month - 1].substring(0, 1), textAlign: TextAlign.center, style: ts(11, color: c.sub)),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
