import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../data.dart';
import '../list_store.dart';
import '../profile.dart';
import '../review_store.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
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
          padding: EdgeInsets.only(top: top + 16, bottom: 32),
          children: [
            if (profile != null)
              _Hero(profile: profile, onEdit: scope?.profiles == null ? null : () => _edit(scope!, profile), onSettings: () => openSettings(context))
            else
              px(
                Row(
                  children: [
                    const Expanded(child: H1('Profile')),
                    IconBtn(I.sliders, label: 'Settings', onTap: () => openSettings(context)),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            if (s.loading)
              px(const Shimmer(width: null, height: 168, radius: 24))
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
              px(_NumbersCard(tiles)),
              const SizedBox(height: 12),
              px(const _StatsLink()),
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
            const SizedBox(height: 24),
            px(const _FriendsLink()),
            const SizedBox(height: 12),
            px(const _ListsLink()),
            const SizedBox(height: 12),
            px(
              Tap(
                label: 'Settings. Account, appearance, data',
                press: false,
                onTap: () => openSettings(context),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 64),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: cardDeco(c, kRCard),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.isDark ? c.bg2 : c.bg, borderRadius: BorderRadius.circular(12)),
                        child: Ic(I.sliders, size: 20, color: c.text),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Settings', style: ts(16, w: FontWeight.w600)),
                            Text('Account, appearance, data', style: ts(13, color: c.sub)),
                          ],
                        ),
                      ),
                      Ic(I.chevR, size: 20, color: c.sub),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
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

/// Who you are: a big avatar, name, handle and when you joined, with Edit and Settings within reach.
class _Hero extends StatelessWidget {
  const _Hero({required this.profile, required this.onEdit, required this.onSettings});
  final Profile profile;
  final VoidCallback? onEdit;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final joined = profile.joined;
    return px(
      Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 12, 24),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(kRHero),
          color: c.card,
          border: Border.all(color: c.isDark ? c.line : c.cardEdge),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [c.accentInk.withValues(alpha: c.isDark ? .16 : .12), c.card],
            stops: const [0, .7],
          ),
        ),
        child: Column(
          children: [
            Align(alignment: Alignment.centerRight, child: IconBtn(I.sliders, label: 'Settings', onTap: onSettings)),
            ProfileAvatar(profile.avatar, size: 96, label: 'Your avatar'),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                children: [
                  H1(profile.displayName, size: 26),
                  const SizedBox(height: 4),
                  Text('@${profile.username}', style: ts(15, color: c.sub)),
                  if (joined != null) ...[
                    const SizedBox(height: 2),
                    Text('Joined ${monthNames[joined.month - 1]} ${joined.year}', style: ts(13, color: c.sub)),
                  ],
                  if (onEdit != null) ...[
                    const SizedBox(height: 16),
                    Tap(
                      label: 'Edit profile',
                      onTap: onEdit,
                      child: Container(
                        height: 44,
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: c.isDark ? c.line : c.edge)),
                        child: Text('Edit', style: ts(14, w: FontWeight.w600)),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The four base numbers on one card, two by two, split by hairlines.
class _NumbersCard extends StatelessWidget {
  const _NumbersCard(this.tiles);
  final List<(String, String)> tiles;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    Widget cell((String, String) t) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(child: Text(t.$1, style: ts(30, w: FontWeight.w700, ls: -.03, height: 1, tab: true))),
            const SizedBox(height: 6),
            Text(t.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w500, color: c.sub)),
          ],
        ),
      ),
    );
    Widget row(int i) => IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [cell(tiles[i]), Container(width: 1, color: c.line), cell(tiles[i + 1])]),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: cardDeco(c, kRCard),
      child: Column(children: [row(0), Container(height: 1, color: c.line), row(2)]),
    );
  }
}

/// The way into Friends: the people you follow and what they have reviewed. Hidden when signed out
/// or when reviews are unavailable.
class _FriendsLink extends StatelessWidget {
  const _FriendsLink();

  @override
  Widget build(BuildContext context) {
    if (!ReviewStore.instance.available || AccountScope.maybeOf(context)?.user == null) return const SizedBox.shrink();
    final c = Ss.of(context);
    return Tap(
      label: 'Friends. People you follow and what they review',
      press: false,
      onTap: () => unawaited(openFriends(context)),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: cardDeco(c, kRCard),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.isDark ? c.bg2 : c.bg, borderRadius: BorderRadius.circular(12)),
              child: Ic(I.users, size: 20, color: c.text),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Friends', style: ts(16, w: FontWeight.w600)),
                  Text('People you follow and what they review', style: ts(13, color: c.sub)),
                ],
              ),
            ),
            Ic(I.chevR, size: 20, color: c.sub),
          ],
        ),
      ),
    );
  }
}

/// The way into Lists. Hidden when signed out or when lists are unavailable.
class _ListsLink extends StatelessWidget {
  const _ListsLink();

  @override
  Widget build(BuildContext context) {
    if (!ListStore.instance.available || AccountScope.maybeOf(context)?.user == null) return const SizedBox.shrink();
    final c = Ss.of(context);
    return Tap(
      label: 'Lists. Make lists of titles and share them',
      press: false,
      onTap: () => openLists(context),
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: cardDeco(c, kRCard),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: c.isDark ? c.bg2 : c.bg, borderRadius: BorderRadius.circular(12)),
              child: Ic(I.list, size: 20, color: c.text),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Lists', style: ts(16, w: FontWeight.w600)),
                  Text('Make lists and share them', style: ts(13, color: c.sub)),
                ],
              ),
            ),
            Ic(I.chevR, size: 20, color: c.sub),
          ],
        ),
      ),
    );
  }
}

/// The way into the Stats screen, where every chart lives.
class _StatsLink extends StatelessWidget {
  const _StatsLink();

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Tap(
      label: 'Watch stats. Hours per month, genres, streaks and top actors',
      onTap: () => openStats(context),
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: c.accentInk.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(kRCard),
          border: Border.all(color: c.accentInk.withValues(alpha: .35)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.accentInk.withValues(alpha: .18)),
              child: Ic(I.trend, size: 22, color: c.accentInk),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Watch stats', style: ts(16, w: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Hours, genres, streaks, top actors', style: ts(13, color: c.sub)),
                ],
              ),
            ),
            Ic(I.chevR, size: 20, color: c.sub),
          ],
        ),
      ),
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
    required this.completed,
  });

  final int movies, seriesDone, episodes, minutes;
  final List<Show> completed; // most recent first

  factory _Stats.of(AppState s) {
    final shelf = s.library;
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

    return _Stats(
      movies: completed.where((t) => t.isMovie).length,
      seriesDone: completed.where((t) => !t.isMovie).length,
      episodes: episodes,
      minutes: minutes,
      completed: completed.take(10).toList(),
    );
  }
}

String _thousands(int n) => n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

String _duration(int minutes) => minutes < 60 ? '$minutes min' : '${_thousands((minutes / 60).round())} h';
