import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../state.dart';
import '../stats.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';

/// A shareable summary of one year of watching, from the same dates as the Stats screen.
class YearReviewScreen extends StatefulWidget {
  const YearReviewScreen({super.key, this.now});

  /// Fixed clock for tests. Null means the real time.
  final DateTime? now;

  @override
  State<YearReviewScreen> createState() => _YearReviewScreenState();
}

class _YearReviewScreenState extends State<YearReviewScreen> {
  int? _year;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final events = watchEvents(s, Tmdb.instance.minutesOf);
    final years = reviewYears(events);
    final thisYear = (widget.now ?? DateTime.now()).year;
    final year = _year ?? (years.contains(thisYear) || years.isEmpty ? thisYear : years.first);
    final r = yearReview(events, year);
    final facts = <(String, String)>[
      ('Watch time', fmtMinutes(r.minutes)),
      ('Titles', '${r.titles}'),
      ('Films', '${r.films}'),
      ('Episodes', '${r.episodes}'),
      ('Longest streak', '${r.longestStreak} ${r.longestStreak == 1 ? 'day' : 'days'}'),
      if (r.topGenre != null) ('Top genre', r.topGenre!),
      if (r.topTitle != null) ('Most watched', r.topTitle!),
      if (r.topActor != null) ('Most-seen actor', r.topActor!),
      if (r.busiestMonth != null) ('Busiest month', monthNames[r.busiestMonth! - 1]),
    ];
    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        px(
          Row(
            children: [
              IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
              const SizedBox(width: 12),
              const Expanded(child: H1('Year in review', size: 24)),
            ],
          ),
        ),
        if (years.length > 1) ...[
          const SizedBox(height: 14),
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                for (final y in years)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Tap(
                      label: '$y',
                      selected: y == year,
                      onTap: () => setState(() => _year = y),
                      child: Container(
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        decoration: BoxDecoration(color: y == year ? c.accent : c.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.cardEdge)),
                        child: Text('$y', style: ts(14, w: FontWeight.w600, color: y == year ? c.onAccent : c.text)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (r.isEmpty)
          px(
            Container(
              padding: const EdgeInsets.all(24),
              decoration: cardDeco(c, kRCard),
              child: Text(
                'Nothing watched in $year yet. Things you mark as watched are dated from now on, and show up here.',
                style: ts(14, color: c.sub, height: 1.4),
              ),
            ),
          )
        else ...[
          px(
            Container(
              padding: const EdgeInsets.all(20),
              decoration: cardDeco(c, kRCard),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your $year', style: hd(26)),
                  const SizedBox(height: 14),
                  for (final f in facts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: Text(f.$1, style: ts(14, color: c.sub))),
                          const SizedBox(width: 12),
                          Flexible(child: Text(f.$2, textAlign: TextAlign.right, style: ts(15, w: FontWeight.w700))),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          px(
            SsButton(
              label: 'Copy to share',
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: r.summary()));
                if (context.mounted) s.showToast('Copied. Paste it into a message.');
              },
            ),
          ),
        ],
      ],
    );
  }
}
