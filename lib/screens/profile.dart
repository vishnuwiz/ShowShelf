import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import '../ui/states.dart';
import 'account.dart';
import 'profile_setup.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> with SingleTickerProviderStateMixin {
  // One clock drives the count-up (0-900ms) and the staggered bars.
  late final _clock = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  int? _bar; // selected month (0-11) of this year; defaults to the current month

  static const _m = ['J', 'F', 'M', 'A', 'M', 'J', 'J', 'A', 'S', 'O', 'N', 'D'];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_clock.status == AnimationStatus.dismissed) {
      MediaQuery.of(context).disableAnimations ? _clock.value = 1 : _clock.forward();
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// Progress of a segment of the clock, in ms.
  double _seg(int start, int dur, [Curve curve = kEase]) => curve.transform(((_clock.value * 1400 - start) / dur).clamp(0.0, 1.0));

  static String _hours(int minutes) => minutes < 60 ? '$minutes min' : '${(minutes / 60).toStringAsFixed(minutes % 60 == 0 ? 0 : 1)} h';

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final p = s.profile;
    final year = today.year;

    // Everything below is worked out from this person's own shelf and activity.
    final done = s.libraryShows('completed');
    final movies = done.where((t) => t.isMovie).length;
    final seriesDone = done.length - movies;
    final minutes = s.activity.values.fold<int>(0, (a, b) => a + b);
    final month = [for (var i = 1; i <= 12; i++) s.minutesIn('$year-${i.toString().padLeft(2, '0')}')];
    final maxMonth = month.fold<int>(0, (a, b) => a > b ? a : b);
    final sel = _bar ?? (today.month - 1);
    final byYear = <int, int>{};
    for (final e in s.activity.entries) {
      final y = int.tryParse(e.key.split('-').first);
      if (y != null) byYear[y] = (byYear[y] ?? 0) + e.value;
    }
    final years = byYear.keys.toList()..sort();
    final maxYear = byYear.values.fold<int>(0, (a, b) => a > b ? a : b);

    final genreCount = <String, int>{};
    final actorCount = <String, int>{};
    for (final t in s.libraryShows().where((t) => s.status[t.id] == 'completed' || s.status[t.id] == 'watching')) {
      if (t.genre.isNotEmpty) genreCount[t.genre] = (genreCount[t.genre] ?? 0) + 1;
      for (final n in t.castNames.take(3)) {
        actorCount[n] = (actorCount[n] ?? 0) + 1;
      }
    }
    final genreList = genreCount.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final genreTotal = genreCount.values.fold<int>(0, (a, b) => a + b);
    final actors = (actorCount.entries.where((e) => e.value > 1).toList()..sort((a, b) => b.value.compareTo(a.value))).take(6).toList();

    return AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final k = _seg(0, 900, Curves.easeOutCubic);
        final stats = [
          ('${(movies * k).round()}', 'Movies watched'),
          ('${(seriesDone * k).round()}', 'Series completed'),
          ('${(s.watched.length * k).round()}', 'Episodes watched'),
          (_hours((minutes * k).round()), 'Total watch time'),
        ];
        return ListView(
          padding: EdgeInsets.only(top: top + 20, bottom: 32),
          children: [
            px(
              Row(
                children: [
                  AvatarOrInitial(avatar: p?.avatar, name: p?.displayName ?? '', size: 72),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        H1(p?.displayName ?? 'Your profile', size: 26),
                        const SizedBox(height: 2),
                        Text(p == null ? '' : '@${p.username} · joined ${monthNames[p.created.month - 1]} ${p.created.year}', style: ts(14, color: c.sub)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            px(
              SsButton(
                label: 'Edit profile',
                secondary: true,
                onTap: () => Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => const ProfileSetupScreen(editing: true))),
              ),
            ),
            const SizedBox(height: 20),
            for (var r = 0; r < 2; r++)
              Padding(
                padding: EdgeInsets.fromLTRB(20, r * 10, 20, 0),
                child: Row(
                  children: [
                    for (var k2 = 0; k2 < 2; k2++) ...[
                      if (k2 > 0) const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: cardDeco(c, 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FittedBox(
                                child: Text(stats[r * 2 + k2].$1, style: ts(30, w: FontWeight.w700, ls: -.03, height: 1, tab: true)),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                stats[r * 2 + k2].$2,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ts(13, w: FontWeight.w500, color: c.sub),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            const H2('Monthly activity', bottom: 4),
            if (maxMonth == 0)
              const InlineNote(icon: I.trend, title: 'No activity yet', body: 'Mark episodes or movies as watched and your month by month activity appears here.')
            else ...[
              px(
                Semantics(
                  liveRegion: true,
                  child: Text('${monthNames[sel]} $year · ${_hours(month[sel])} watched', style: ts(13, color: c.sub)),
                ),
              ),
              const SizedBox(height: 12),
              px(
                SizedBox(
                  height: 150,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < 12; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: Tap(
                            press: false,
                            selected: i == sel,
                            label: '${monthNames[i]}, ${_hours(month[i])}',
                            onTap: () => setState(() => _bar = i),
                            child: Column(
                              children: [
                                Expanded(
                                  child: Align(
                                    alignment: Alignment.bottomCenter,
                                    child: FractionallySizedBox(
                                      heightFactor: (.02 + (month[i] / maxMonth - .02) * _seg(100 + i * 40, 700)).clamp(.02, 1),
                                      child: AnimatedContainer(
                                        duration: ms(context, 250),
                                        decoration: BoxDecoration(
                                          color: i == sel ? c.accentInk : c.line,
                                          borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(3)),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  _m[i],
                                  style: ts(11, w: FontWeight.w600, color: c.sub, height: 1),
                                ),
                                const SizedBox(height: 2),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            if (years.isNotEmpty) ...[
              const H2('Year by year'),
              for (final y in years)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text('$y', style: ts(14, w: FontWeight.w600)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Bar(value: byYear[y]! / maxYear * _seg(100, 900), height: 10, duration: 0)),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 64,
                        child: Text(
                          _hours(byYear[y]!),
                          textAlign: TextAlign.right,
                          style: ts(14, color: c.sub, tab: true),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            const H2('Favourite genres', top: 14),
            if (genreList.isEmpty)
              const InlineNote(icon: I.star, title: 'No favourites yet', body: 'Your most-watched genres show up once you have titles in progress or completed.')
            else
              for (final (i, g) in genreList.take(5).indexed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(g.key, style: ts(14, w: FontWeight.w500)),
                          ),
                          Text(
                            '${(g.value / genreTotal * 100).round()}%',
                            style: ts(14, w: FontWeight.w500, color: c.sub, tab: true),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Bar(value: g.value / genreList.first.value * _seg(100 + i * 60, 900), duration: 0),
                    ],
                  ),
                ),
            const H2('Most-watched actors', top: 14),
            if (actors.isEmpty)
              const InlineNote(icon: I.user, title: 'Not enough to show', body: 'Actors who appear in more than one title on your shelf are listed here.')
            else
              HRow(
                children: [
                  for (final (i, a) in actors.indexed)
                    SizedBox(
                      width: 92,
                      child: Column(
                        children: [
                          Avatar(a.key, color: hsl(i * 70 + 200, 35, 32)),
                          const SizedBox(height: 8),
                          Text(
                            a.key,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: ts(13, w: FontWeight.w600, height: 1.25),
                          ),
                          const SizedBox(height: 2),
                          Text('${a.value} titles', style: ts(12, color: c.sub)),
                        ],
                      ),
                    ),
                ],
              ),
            const H2('Recently completed'),
            if (done.isEmpty)
              const InlineNote(icon: I.check, title: 'Nothing completed yet', body: 'Movies and series you finish will be listed here.')
            else
              HRow(
                children: [
                  for (final t in done.take(8))
                    PosterCard(t, width: 104, onTap: () => openTitle(context, t.id), caption: s.ratings[t.id] == null ? 'Not rated' : '${s.ratings[t.id]} of 5', star: c.accentInk),
                ],
              ),
            const AccountSection(),
            const H2('Settings'),
            px(
              Container(
                padding: const EdgeInsets.all(16),
                decoration: cardDeco(c, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Appearance', style: ts(15, w: FontWeight.w600)),
                    const SizedBox(height: 10),
                    Segmented(
                      labels: const ['Dark', 'Light'],
                      icons: const [I.moon, I.sun],
                      index: s.dark ? 0 : 1,
                      track: c.bg,
                      radius: 14,
                      onTap: (i) => s.setDark(i == 0),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Posters and movie data from TMDB. This product uses the TMDB API but is not endorsed or certified by TMDB.',
                textAlign: TextAlign.center,
                style: ts(12, color: c.sub, height: 1.4),
              ),
            ),
          ],
        );
      },
    );
  }
}
