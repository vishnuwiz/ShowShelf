import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/art.dart';
import '../ui/avatars.dart';
import '../ui/brand_mark.dart';
import '../ui/kit.dart';
import '../ui/reel.dart';
import '../ui/web_frame.dart';
import 'activity.dart';
import 'people.dart';
import 'suggestions.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Tmdb.instance, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final profile = AccountScope.maybeOf(context)?.profile;
    final tmdb = Tmdb.instance;
    final loading = s.loading;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(tmdb.loadPicks()));
    // Only films the person has not met yet: nothing on the shelf, rated or started.
    final fresh = [for (final t in tmdb.picks) if (!s.status.containsKey(t.id) && !s.ratings.containsKey(t.id)) t];

    final upNext = tmdb.upcoming.where((r) => r.type != RelType.movie && remoteShows.containsKey(r.id)).take(3).toList();
    final airingToday = tmdb.upcoming.where((r) => DateUtils.isSameDay(r.d, today)).length;
    final current = s.current;
    final recent = [for (final t in s.library) if (s.status[t.id] == 'completed' || s.status[t.id] == 'watching') t].take(8).toList();

    int count(String st) => s.status.values.where((v) => v == st).length;
    final libStats = [
      ('Watching', count('watching'), 'watching'),
      ('Completed', count('completed'), 'completed'),
      ('Watchlist', count('plan'), 'plan'),
    ];

    final head = <Widget>[
        px(
          Row(
            children: [
              ShowShelfMark(width: 26, color: c.isDark ? kLime : c.accentInk),
              const SizedBox(width: 10),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'Show', style: TextStyle(color: c.text)),
                      TextSpan(text: 'Shelf', style: TextStyle(color: c.accentInk)),
                    ],
                    style: hd(21),
                  ),
                ),
              ),
              IconBtn(I.search, label: 'Search', onTap: () => openSearch(context)),
              const SizedBox(width: 8),
              const FriendsButton(),
              const ActivityButton(),
              IconBtn(
                I.bell,
                label: airingToday == 0 ? 'Releases calendar' : 'Releases calendar, $airingToday today',
                badge: airingToday > 0,
                onTap: () => s.setTab(3),
              ),
              const SizedBox(width: 8),
              Tap(
                label: 'Open profile',
                onTap: () => s.setTab(4),
                child: profile == null
                    ? Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: c.card),
                        child: Ic(I.user, size: 20, color: c.sub),
                      )
                    : ProfileAvatar(profile.avatar, size: 44),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
    ];
    final greet = <Widget>[
        px(Text(_greeting, style: ts(14, color: c.sub))),
        const SizedBox(height: 2),
        px(H1(profile == null ? 'Welcome back' : 'Welcome back, ${profile.displayName}', size: 28)),
    ];
    final cont = <Widget>[
        const H2('Continue watching', bottom: 12),
        px(
          loading
              ? const Shimmer(width: null, height: 280, radius: 28)
              : current == null
              ? _NothingInProgress(emptyShelf: s.status.isEmpty)
              : _ContinueCard(current),
        ),
    ];
    final upn = <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Up next', style: ts(17, w: FontWeight.w600, ls: -.01)),
                ),
              ),
              Tap(
                press: false,
                onTap: () => s.setTab(3),
                child: SizedBox(
                  height: 44,
                  child: Center(
                    child: Text(
                      'Calendar',
                      style: ts(14, w: FontWeight.w600, color: c.accentInk),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (loading || tmdb.upcomingLoading)
          for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 10), child: Shimmer(width: null, height: 76, radius: 18))
        else if (upNext.isEmpty)
          px(
            Text(
              s.status.isEmpty ? 'Add series to your shelf to see their next episodes here.' : 'No new episodes announced for series on your shelf.',
              style: ts(14, color: c.sub, height: 1.4),
            ),
          )
        else
          for (final r in upNext) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: _UpNextRow(r)),
    ];
    final lib = <Widget>[
        const H2('Your library', top: 18),
        px(
          loading
              ? Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(width: 10), const Expanded(child: Shimmer(width: null, height: 76, radius: 18))],
                  ],
                )
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: 1),
                  duration: ms(context, 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, k, _) => Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(
                          child: Tap(
                            onTap: () => s.openLibrary(libStats[i].$3),
                            label: '${libStats[i].$2} ${libStats[i].$1}. Open in library',
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: cardDeco(c, kRCard),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('${(libStats[i].$2 * k).round()}', style: ts(28, w: FontWeight.w700, ls: -.03, height: 1, tab: true)),
                                  const SizedBox(height: 6),
                                  Text(
                                    libStats[i].$1,
                                    style: ts(13, w: FontWeight.w500, color: c.sub),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
    ];
    final picks = <Widget>[
        if (tmdb.enabled) ...[
          const SizedBox(height: 26),
          px(const FilmStrip()),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text('Random picks', style: ts(17, w: FontWeight.w600, ls: -.01)),
                  ),
                ),
                Tap(
                  label: 'Shuffle random picks',
                  press: false,
                  onTap: tmdb.picksLoading ? null : () => unawaited(tmdb.loadPicks(again: true)),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        ReelSpinner(spinning: tmdb.picksLoading, size: 18),
                        const SizedBox(width: 6),
                        Text('Shuffle', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (tmdb.picksLoading && fresh.isEmpty)
            HRow(children: [for (var i = 0; i < 4; i++) const Shimmer(width: 112, height: 168)])
          else if (fresh.isEmpty && tmdb.picksError != null)
            px(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tmdb.picksError!, style: ts(14, color: c.sub, height: 1.4)),
                  const SizedBox(height: 12),
                  SsButton(label: 'Try again', onTap: () => unawaited(tmdb.loadPicks(again: true))),
                ],
              ),
            )
          else if (fresh.isNotEmpty)
            HRow(
              children: [
                for (final t in fresh)
                  PosterCard(
                    t,
                    key: ValueKey('pick-${t.id}'),
                    width: 112,
                    pop: true,
                    onTap: () => openTitle(context, t.id),
                    caption: [if (t.r > 0) t.r.toStringAsFixed(1), if (t.year > 0) '${t.year}'].join(' · '),
                    star: c.accentInk,
                  ),
              ],
            ),
        ],
        const LocalSuggestions(),
    ];
    final recentW = <Widget>[
        if (loading) ...[
          const H2('Recently watched', top: 28),
          HRow(children: [for (var i = 0; i < 4; i++) const Shimmer(width: 112, height: 168)]),
        ] else if (recent.isNotEmpty) ...[
          const H2('Recently watched', top: 28),
          HRow(
            children: [
              for (final t in recent)
                PosterCard(
                  t,
                  width: 112,
                  pop: true,
                  onTap: () => openTitle(context, t.id),
                  caption: [if (s.ratings[t.id] != null) '${s.ratings[t.id]}', if (t.year > 0) '${t.year}'].join(' · '),
                  star: c.sub,
                ),
            ],
          ),
        ],
    ];

    // Phone: one list. Wide window: what to watch on the left, what is coming and the counts on the right.
    if (!Bp.isDesktop(context)) {
      return ListView(padding: EdgeInsets.only(top: top + 16, bottom: 32), children: [...head, ...greet, ...cont, ...upn, ...lib, ...picks, ...recentW]);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: ListView(padding: const EdgeInsets.only(top: 28, bottom: 32), children: [Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(mainAxisAlignment: MainAxisAlignment.end, children: const [FriendsButton(), ActivityButton()])), ...greet, ...cont, ...picks, ...recentW])),
        SizedBox(width: 380, child: ListView(padding: const EdgeInsets.only(top: 28, bottom: 32), children: [...upn, ...lib])),
      ],
    );
  }
}

/// Home when no series is in progress: a short prompt and a way to find something.
class _NothingInProgress extends StatelessWidget {
  const _NothingInProgress({required this.emptyShelf});
  final bool emptyShelf;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Entrance(
      fx: Fx.pop,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        decoration: cardDeco(c, 24),
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent),
              child: Ic(I.library, size: 24, color: c.onAccent),
            ),
            const SizedBox(height: 12),
            Text(emptyShelf ? 'Your shelf is empty' : 'Nothing in progress', style: ts(17, w: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              emptyShelf ? 'Find a series or film to start tracking.' : 'Mark a series as Watching and its next episode shows up here.',
              textAlign: TextAlign.center,
              style: ts(14, color: c.sub, height: 1.4),
            ),
            const SizedBox(height: 16),
            SsButton(label: 'Discover something', onTap: () => AppScope.of(context).setTab(1)),
          ],
        ),
      ),
    );
  }
}

/// The series to continue, with its next episode and a button to mark it watched.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard(this.t);
  final Show t;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final nx = s.nextEp(t)!;
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(Tmdb.instance.loadEpisodes(t)));

    final done = s.watchedCount(t) + (s.marking ? 1 : 0);
    final pct = t.totalEps == 0 ? 0.0 : done / t.totalEps;
    final mins = Tmdb.instance.minutesOf(t, nx.s, nx.e);
    final backdrop = Tmdb.instance.backdropFor(t);

    return SizedBox(
      height: 280,
      child: ArtBox(
        Art.of(t),
        radius: 28,
        child: Stack(
          children: [
            if (backdrop != null) Positioned.fill(child: RemoteArt(backdrop)),
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x00101114), Color(0xE6101114)],
                    stops: [.3, 1],
                  ),
                ),
              ),
            ),
            Positioned(top: 14, right: 14, child: _Ring(pct, title: t.title)),
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Entrance(
                    key: ValueKey('${t.id}-${nx.s}-${nx.e}'),
                    child: Tap(
                      label: 'Open ${t.title}, season ${nx.s} episode ${nx.e}',
                      onTap: () => openTitle(context, t.id),
                      press: false,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ['Season ${nx.s} · Episode ${nx.e}', if (mins != null) '$mins min'].join(' · '),
                            style: ts(12, w: FontWeight.w600, color: Colors.white.withValues(alpha: .8)),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            t.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: ts(24, w: FontWeight.w700, ls: -.02, height: 1.15, color: Colors.white),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            Tmdb.instance.titleOf(t, nx.s, nx.e),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ts(14, color: Colors.white.withValues(alpha: .85)),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Tap(
                    onTap: () => s.markNext(t.id),
                    child: AnimatedContainer(
                      duration: ms(context, 300),
                      height: 48,
                      decoration: BoxDecoration(color: s.marking ? c.ok : c.accent, borderRadius: BorderRadius.circular(24)),
                      alignment: Alignment.center,
                      child: s.marking
                          ? Entrance(
                              fx: Fx.pop,
                              duration: 500,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  DrawCheck(size: 20, color: c.onOk),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Watched',
                                    style: ts(15, w: FontWeight.w600, color: c.onOk),
                                  ),
                                ],
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Ic(I.check, size: 20, stroke: 2.2, color: c.onAccent),
                                const SizedBox(width: 8),
                                Text(
                                  'Mark as watched',
                                  style: ts(15, w: FontWeight.w600, color: c.onAccent),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Circular progress for the whole series.
class _Ring extends StatelessWidget {
  const _Ring(this.value, {required this.title});
  final double value;
  final String title;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${(value * 100).round()} percent of $title watched',
    child: TweenAnimationBuilder<double>(
      tween: Tween(end: value),
      duration: ms(context, 900),
      curve: kEase,
      builder: (_, v, _) => CustomPaint(
        size: const Size.square(52),
        painter: _RingPainter(v),
        child: SizedBox(
          width: 52,
          height: 52,
          child: Center(
            child: Text(
              '${(value * 100).round()}%',
              style: ts(11, w: FontWeight.w700, color: Colors.white, tab: true),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.v);
  final double v;

  @override
  void paint(Canvas canvas, Size size) {
    final o = size.center(Offset.zero);
    canvas.drawCircle(o, 21, Paint()..color = const Color(0x99101114));
    canvas.drawCircle(
      o,
      21,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = const Color(0x47FFFFFF),
    );
    canvas.drawArc(
      Rect.fromCircle(center: o, radius: 21),
      -1.5708,
      6.2832 * v,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..color = Ss.dark.accent,
    );
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v;
}

class _UpNextRow extends StatelessWidget {
  const _UpNextRow(this.r);
  final Release r;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final t = byId(r.id);
    final on = s.reminders.contains(r.key);
    return TitleRow(
      t,
      line2: r.label,
      line3: DateUtils.isSameDay(r.d, today) ? 'Today' : fmtDay(r.d),
      onTap: () => openTitle(context, t.id),
      trailing: Tap(
        label: 'Remind me about ${t.title}, ${r.label}',
        toggled: on,
        onTap: () => s.toggleReminder(r.key),
        child: AnimatedContainer(
          duration: ms(context, 250),
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: on ? c.accent : c.bg, borderRadius: BorderRadius.circular(14)),
          alignment: Alignment.center,
          child: Pop(trigger: on, wiggle: true, child: Ic(I.bell, fill: on, color: on ? c.onAccent : c.sub)),
        ),
      ),
    );
  }
}
