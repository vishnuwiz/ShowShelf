import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../data.dart';
import '../profile.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_clock.status == AnimationStatus.dismissed && !AppScope.of(context).loading) {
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

  void _edit(AccountScope scope, Profile p) => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ProfileSetupScreen(store: scope.profiles!, initial: p, onSaved: (np) => scope.setProfile?.call(np)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final scope = AccountScope.maybeOf(context);
    final profile = scope?.profile;
    final st = _Stats.of(s);

    return AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final k = _seg(0, 900, Curves.easeOutCubic);
        final tiles = [
          ('${(st.movies * k).round()}', 'Movies watched'),
          ('${(st.seriesDone * k).round()}', 'Series completed'),
          (_thousands((st.episodes * k).round()), 'Episodes watched'),
          (_duration((st.minutes * k).round()), 'Watch time'),
        ];
        return ListView(
          padding: EdgeInsets.only(top: top + 20, bottom: 32),
          children: [
            const BrandHeader(),
            const SizedBox(height: 18),
            if (profile != null)
              px(
                Row(
                  children: [
                    ProfileAvatar(profile.avatar, size: 72, label: 'Your avatar'),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          H1(profile.displayName, size: 26),
                          const SizedBox(height: 2),
                          Text(
                            ['@${profile.username}', if (profile.joined case final j?) 'joined ${monthNames[j.month - 1]} ${j.year}'].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(14, color: c.sub),
                          ),
                        ],
                      ),
                    ),
                    if (scope?.profiles != null) ...[
                      const SizedBox(width: 8),
                      Tap(
                        label: 'Edit profile',
                        onTap: () => _edit(scope!, profile),
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: c.isDark ? c.line : c.edge),
                          ),
                          child: Text('Edit', style: ts(14, w: FontWeight.w600)),
                        ),
                      ),
                    ],
                  ],
                ),
              )
            else
              px(const H1('Profile')),
            const SizedBox(height: 20),
            if (s.loading)
              for (var r = 0; r < 2; r++)
                Padding(
                  padding: EdgeInsets.fromLTRB(20, r * 10, 20, 0),
                  child: const Row(
                    children: [
                      Expanded(child: Shimmer(width: null, height: 86, radius: 18)),
                      SizedBox(width: 10),
                      Expanded(child: Shimmer(width: null, height: 86, radius: 18)),
                    ],
                  ),
                )
            else if (s.status.isEmpty)
              px(
                Entrance(
                  fx: Fx.pop,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: cardDeco(c, 20),
                    child: Column(
                      children: [
                        Text('No stats yet', style: ts(17, w: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(
                          'Track the films and series you watch and your stats build up here.',
                          textAlign: TextAlign.center,
                          style: ts(14, color: c.sub, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        SsButton(label: 'Discover something', onTap: () => s.setTab(1)),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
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
                                  child: Text(tiles[r * 2 + k2].$1, style: ts(30, w: FontWeight.w700, ls: -.03, height: 1, tab: true)),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  tiles[r * 2 + k2].$2,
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Tap(
                  label: 'Watch stats. Hours per month, genre split and streaks',
                  onTap: () => openStats(context),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: cardDeco(c, 18),
                    child: Row(
                      children: [
                        Ic(I.trend, size: 22, color: c.text),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Watch stats', style: ts(16, w: FontWeight.w600)),
                              Text('Hours per month, genres, streaks', style: ts(13, color: c.sub)),
                            ],
                          ),
                        ),
                        Ic(I.chevR, size: 20, color: c.sub),
                      ],
                    ),
                  ),
                ),
              ),
              if (st.genres.isNotEmpty) ...[
                const H2('Favourite genres', top: 24),
                for (final (i, g) in st.genres.indexed)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(g.$1, style: ts(14, w: FontWeight.w500))),
                            Text('${g.$2}%', style: ts(14, w: FontWeight.w500, color: c.sub, tab: true)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Bar(value: g.$2 / st.genres.first.$2 * _seg(100 + i * 60, 900), duration: 0),
                      ],
                    ),
                  ),
              ],
              if (st.actors.isNotEmpty) ...[
                const H2('Most-watched actors', top: 14),
                HRow(
                  children: [
                    for (final (i, a) in st.actors.indexed)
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
              if (st.completed.isNotEmpty) ...[
                const H2('Recently completed'),
                HRow(
                  children: [
                    for (final t in st.completed)
                      PosterCard(
                        t,
                        width: 104,
                        onTap: () => openTitle(context, t.id),
                        caption: s.ratings[t.id] == null ? 'Not rated' : '${s.ratings[t.id]} of 5',
                        star: s.ratings[t.id] == null ? null : c.accentInk,
                      ),
                  ],
                ),
              ],
            ],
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
                      onTap: (i) => s.setDark(i == 0),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Haptic feedback', style: ts(15, w: FontWeight.w600)),
                              const SizedBox(height: 2),
                              Text('A tap you can feel on ticks, stars and finished series.', style: ts(13, color: c.sub, height: 1.35)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SsSwitch(on: s.haptics, label: 'Haptic feedback', onTap: () => s.setHaptics(!s.haptics)),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(height: 1, color: c.line),
                    Tap(
                      label: 'All settings',
                      press: false,
                      onTap: () => openSettings(context),
                      child: SizedBox(
                        height: 48,
                        child: Row(
                          children: [
                            Expanded(child: Text('All settings', style: ts(15, w: FontWeight.w600))),
                            Ic(I.chevR, size: 20, color: c.sub),
                          ],
                        ),
                      ),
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

/// Numbers for the Profile screen, all worked out from the person's own shelf.
class _Stats {
  const _Stats({
    required this.movies,
    required this.seriesDone,
    required this.episodes,
    required this.minutes,
    required this.genres,
    required this.actors,
    required this.completed,
  });

  final int movies, seriesDone, episodes, minutes;
  final List<(String, int)> genres; // name, percent of watched titles
  final List<(String, int)> actors; // name, number of watched titles
  final List<Show> completed; // most recent first

  factory _Stats.of(AppState s) {
    final shelf = s.library;
    final seen = [for (final t in shelf) if (s.status[t.id] == 'completed' || s.status[t.id] == 'watching') t];
    final completed = [for (final t in shelf) if (s.status[t.id] == 'completed') t];

    var minutes = 0, episodes = 0;
    for (final t in shelf) {
      if (t.isMovie) {
        if (s.status[t.id] == 'completed') minutes += t.run;
        continue;
      }
      for (var se = 1; se <= t.seasons.length; se++) {
        for (var e = 1; e <= t.seasons[se - 1]; e++) {
          if (!s.isWatched(t.id, se, e)) continue;
          episodes++;
          minutes += Tmdb.instance.minutesOf(t, se, e) ?? 0;
        }
      }
    }

    final g = <String, int>{};
    for (final t in seen) {
      if (t.genre.isNotEmpty) g[t.genre] = (g[t.genre] ?? 0) + 1;
    }
    final total = g.values.fold(0, (a, b) => a + b);
    final genres = (g.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(5).map((e) => (e.key, (e.value * 100 / total).round())).toList();

    final a = <String, int>{};
    for (final t in seen) {
      for (final n in t.castNames.take(5)) {
        a[n] = (a[n] ?? 0) + 1;
      }
    }
    final actors = (a.entries.toList()..sort((x, y) => y.value.compareTo(x.value))).take(6).map((e) => (e.key, e.value)).toList();

    return _Stats(
      movies: completed.where((t) => t.isMovie).length,
      seriesDone: completed.where((t) => !t.isMovie).length,
      episodes: episodes,
      minutes: minutes,
      genres: genres,
      actors: actors,
      completed: completed.take(10).toList(),
    );
  }
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

String _duration(int minutes) => minutes < 60 ? '$minutes min' : '${_thousands((minutes / 60).round())} h';
