import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/art.dart';
import '../ui/avatars.dart';
import '../ui/brand_mark.dart';
import '../ui/kit.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  String get _greeting {
    final h = DateTime.now().hour;
    return h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;
    final p = s.profile;

    final tracked = s.libraryShows().where((t) => s.status[t.id] != 'dropped' && s.status[t.id] != 'completed');
    final upNext = releasesOf(tracked).where((r) => !r.d.isBefore(today)).take(3).toList();
    final libStats = [('Watching', s.count('watching'), 'watching'), ('Completed', s.count('completed'), 'completed'), ('Watchlist', s.count('plan'), 'plan')];
    final recent = s.libraryShows('completed').take(8).toList();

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
              Tap(
                label: 'Open profile',
                onTap: () => s.setTab(4),
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(child: AvatarOrInitial(avatar: p?.avatar, name: p?.displayName ?? '', size: 40)),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        px(Text(_greeting, style: ts(14, color: c.sub))),
        const SizedBox(height: 2),
        px(H1(p == null ? 'Welcome back' : 'Welcome back, ${p.displayName}', size: 28)),
        const H2('Continue watching', bottom: 12),
        px(s.restored ? const _ContinueCard() : const Shimmer(width: null, height: 280, radius: 24)),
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
        if (upNext.isEmpty)
          px(
            _Note(
              icon: I.calendar,
              title: 'No upcoming releases',
              body: s.status.isEmpty ? 'Add series and movies to your shelf and their release dates appear here.' : 'None of the titles on your shelf have a new release date yet.',
            ),
          )
        else
          for (final r in upNext) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: _UpNextRow(r)),
        const H2('Your library', top: 18),
        px(
          TweenAnimationBuilder<double>(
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
        const H2('Recently watched', top: 28),
        if (recent.isEmpty)
          px(const _Note(icon: I.check, title: 'Nothing finished yet', body: 'Titles you mark as completed will show up here.'))
        else
          HRow(
            children: [
              for (final t in recent)
                PosterCard(
                  t,
                  width: 112,
                  pop: true,
                  onTap: () => openTitle(context, t.id),
                  caption: '${s.ratings[t.id] ?? '–'} · ${t.year}',
                  star: c.sub,
                ),
            ],
          ),
      ],
    );
  }
}

/// A quiet card for a section with nothing in it yet.
class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.title, required this.body});
  final String icon, title, body;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: cardDeco(c, 18),
      child: Row(
        children: [
          Ic(icon, size: 24, color: c.accentInk),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ts(15, w: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(body, style: ts(13, color: c.sub, height: 1.4)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Rebuilds when TMDB delivers episode details.
class _ContinueCard extends StatelessWidget {
  const _ContinueCard();

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: Tmdb.instance, builder: (context, _) => const _ContinueCardBody());
}

class _ContinueCardBody extends StatelessWidget {
  const _ContinueCardBody();

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final c = Ss.of(context);
    final t = s.continueShow;

    if (t == null) {
      return Entrance(
        fx: Fx.pop,
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: cardDeco(c, 24),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent),
                child: Ic(I.library, size: 24, color: c.onAccent),
              ),
              const SizedBox(height: 12),
              Text(s.status.isEmpty ? 'Your shelf is empty' : 'Nothing in progress', style: ts(17, w: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                s.status.isEmpty ? 'Find a series you like and mark its episodes as you watch.' : 'Start a series and your next episode shows up here.',
                textAlign: TextAlign.center,
                style: ts(14, color: c.sub, height: 1.4),
              ),
              const SizedBox(height: 16),
              SsButton(label: 'Discover something', onTap: () => s.setTab(1)),
            ],
          ),
        ),
      );
    }

    final nx = s.nextEp(t)!;
    final done = s.watchedCount(t) + (s.marking ? 1 : 0);
    final pct = (done / t.totalEps).clamp(0.0, 1.0);
    final mins = Tmdb.instance.minutesOf(t, nx.s, nx.e);
    final backdrop = Tmdb.instance.backdropFor(t) ?? Tmdb.instance.posterFor(t);
    final epName = Tmdb.instance.titleOf(t, nx.s, nx.e);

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
            Positioned(top: 14, right: 14, child: _Ring(pct, t.title)),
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
                            'Season ${nx.s} · Episode ${nx.e}${mins == null ? '' : ' · $mins min'}',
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
                          Text(epName, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, color: Colors.white.withValues(alpha: .85))),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Bar(value: pct, height: 5, duration: 900, color: Ss.dark.accent, track: Colors.white.withValues(alpha: .25)),
                      ),
                      const SizedBox(width: 10),
                      Text('$done of ${t.totalEps} episodes', style: ts(12, color: Colors.white.withValues(alpha: .85), tab: true)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Tap(
                    onTap: s.markHome,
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
  const _Ring(this.value, this.title);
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
      line3: fmtDay(r.d),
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
          child: Ic(I.bell, fill: on, color: on ? c.onAccent : c.sub),
        ),
      ),
    );
  }
}
