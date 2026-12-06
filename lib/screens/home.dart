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

    return ListView(
      padding: EdgeInsets.only(top: top + 16, bottom: 32),
      children: [
        px(
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: c.accent,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.edge),
                ),
                alignment: Alignment.center,
                child: const ShowShelfMark(width: 17, color: kCharcoal),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: 'Show', style: TextStyle(color: c.text)),
                      TextSpan(text: 'Shelf', style: TextStyle(color: c.accentInk)),
                    ],
                    style: ts(18, w: FontWeight.w700, ls: -.02).copyWith(fontFamily: 'Poppins'),
                  ),
                ),
              ),
              IconBtn(I.search, label: 'Search', onTap: () => openSearch(context)),
              const SizedBox(width: 8),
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
        px(Text(_greeting, style: ts(14, color: c.sub))),
        const SizedBox(height: 2),
        px(H1(profile == null ? 'Welcome back' : 'Welcome back, ${profile.displayName}', size: 28)),
        const H2('Continue watching', bottom: 12),
        px(
          loading
              ? const Shimmer(width: null, height: 280, radius: 24)
              : current == null
              ? _NothingInProgress(emptyShelf: s.status.isEmpty)
              : _ContinueCard(current),
        ),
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
                              decoration: cardDeco(c, 18),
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
        if (tmdb.enabled && !loading) const _RandomPicks(),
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
      ],
    );
  }
}

/// A row of random films and series from TMDB that are not on the shelf, new on every visit.
/// The reel button deals a fresh set.
class _RandomPicks extends StatefulWidget {
  const _RandomPicks();
  @override
  State<_RandomPicks> createState() => _RandomPicksState();
}

class _RandomPicksState extends State<_RandomPicks> {
  Future<List<Show>>? _future;
  int _spin = 0;

  Future<List<Show>> _load(Set<String> onShelf) => Tmdb.instance.randomPicks(exclude: onShelf);

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final onShelf = s.status.keys.toSet();
    _future ??= _load(onShelf);
    return FutureBuilder<List<Show>>(
      future: _future,
      builder: (context, snap) {
        final waiting = snap.connectionState != ConnectionState.done;
        final list = [for (final t in snap.data ?? const <Show>[]) if (!onShelf.contains(t.id)) t];
        if (!waiting && !snap.hasError && list.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 26),
            const FilmStrip(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text('Random picks', style: ts(17, w: FontWeight.w600, ls: -.01)),
                        ),
                        const SizedBox(height: 2),
                        Text('Something you have not seen yet', style: ts(13, color: c.sub)),
                      ],
                    ),
                  ),
                  Tap(
                    label: 'Shuffle random picks',
                    onTap: waiting
                        ? null
                        : () => setState(() {
                            _spin++;
                            _future = _load(onShelf);
                          }),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: waiting ? const SpinningReel(size: 24) : ReelButtonIcon(spin: _spin, size: 24),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            if (waiting)
              HRow(children: [for (var i = 0; i < 4; i++) const Shimmer(width: 132, height: 198, radius: 14)])
            else if (snap.hasError)
              px(
                Tap(
                  label: 'Could not load random picks. Try again',
                  onTap: () => setState(() => _future = _load(onShelf)),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(c, 18),
                    child: Row(
                      children: [
                        Ic(I.alert, size: 20, color: c.sub),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            snap.error is TmdbException ? (snap.error as TmdbException).message : 'Could not load random picks.',
                            style: ts(13, color: c.sub, height: 1.35),
                          ),
                        ),
                        Text('Try again', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              )
            else
              Entrance(
                key: ValueKey(_spin),
                child: HRow(
                  children: [
                    for (final t in list)
                      PosterCard(
                        t,
                        width: 132,
                        radius: 14,
                        pop: true,
                        onTap: () => openTitle(context, t.id),
                        caption: [if (t.r > 0) t.r.toStringAsFixed(1), if (t.year > 0) '${t.year}'].join(' · '),
                        star: c.sub,
                      ),
                  ],
                ),
              ),
          ],
        );
      },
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
              child: FilmReel(size: 28, color: c.onAccent, hub: c.accent),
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
        radius: 24,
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
                      decoration: BoxDecoration(color: s.marking ? c.ok : c.accent, borderRadius: BorderRadius.circular(16)),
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
