import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/art.dart';
import '../ui/kit.dart';
import '../ui/states.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  String filter = 'all';
  Genre? genre;
  Future<DiscoverData>? _data;
  Future<List<Show>>? _genreData;

  static const _chips = [('all', 'All'), ('movies', 'Movies'), ('series', 'Series'), ('anime', 'Anime')];

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    if (Tmdb.instance.enabled) _data = Tmdb.instance.discover();
  }

  bool _ok(Show t) => switch (filter) {
    'movies' => t.kind == Kind.movie,
    'series' => t.kind == Kind.series,
    'anime' => t.kind == Kind.anime,
    _ => true,
  };

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;

    Widget row(List<Show> list, {double width = 112, bool pop = false}) => HRow(
      children: [
        for (final t in list)
          PosterCard(
            t,
            width: width,
            radius: width > 140 ? 14 : 12,
            pop: pop,
            onTap: () => openTitle(context, t.id),
            caption: [if (t.r > 0) t.r.toStringAsFixed(1), if (t.year > 0) '${t.year}'].join(' · '),
            star: c.sub,
          ),
      ],
    );

    Widget sections(DiscoverData d) {
      final trending = d.trending.where(_ok).toList();
      final movies = d.movies.where(_ok).toList();
      final series = d.series.where(_ok).toList();
      final rated = d.topRated.where(_ok).toList();
      if (trending.isEmpty && movies.isEmpty && series.isEmpty && rated.isEmpty) {
        return EmptyState(
          icon: I.compass,
          title: 'Nothing to show here',
          message: filter == 'anime' ? 'No trending anime right now. Try the search to find a specific title.' : 'TMDB returned nothing for this filter.',
          padTop: 24,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (trending.isNotEmpty) ...[const H2('Trending this week'), row(trending.take(10).toList(), width: 152, pop: true)],
          if (movies.isNotEmpty) ...[const H2('Popular movies'), row(movies)],
          if (series.isNotEmpty) ...[const H2('Popular TV series'), row(series)],
          if (rated.isNotEmpty) ...[
            const H2('Top rated'),
            for (final (i, t) in rated.take(5).indexed)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: TitleRow(
                  t,
                  line2: [t.kindLabel, if (t.genre.isNotEmpty) t.genre, if (t.year > 0) '${t.year}'].join(' · '),
                  onTap: () => openTitle(context, t.id),
                  leading: SizedBox(
                    width: 22,
                    child: Text(
                      '${i + 1}',
                      textAlign: TextAlign.center,
                      style: ts(15, w: FontWeight.w700, color: c.sub),
                    ),
                  ),
                  trailing: Rating(t.r.toStringAsFixed(1)),
                ),
              ),
          ],
        ],
      );
    }

    final skeleton = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: const [
        Padding(padding: EdgeInsets.fromLTRB(20, 26, 20, 12), child: Shimmer(width: 160, height: 18, radius: 8)),
        PosterRowSkeleton(width: 152, count: 3),
        Padding(padding: EdgeInsets.fromLTRB(20, 26, 20, 12), child: Shimmer(width: 140, height: 18, radius: 8)),
        PosterRowSkeleton(),
      ],
    );

    return ListView(
      padding: EdgeInsets.only(top: top + 20, bottom: 32),
      children: [
        px(const H1('Discover')),
        const SizedBox(height: 14),
        px(
          Tap(
            label: 'Search movies, series and people',
            onTap: () => openSearch(context),
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: cardDeco(c, 16),
              child: Row(
                children: [
                  Ic(I.search, size: 20, color: c.sub),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Search movies, series, people',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ts(15, color: c.sub),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        PillRow(
          children: [for (final ch in _chips) Pill(ch.$2, on: filter == ch.$1, onTap: () => setState(() => filter = ch.$1))],
        ),
        if (!Tmdb.instance.enabled)
          const EmptyState(
            icon: I.compass,
            title: 'TMDB is not connected',
            message: 'Discover loads trending and popular titles from TMDB. Run the app with --dart-define-from-file=tmdb.json to turn it on.',
          )
        else ...[
          // Re-key on filter so the sections replay their entrance.
          FutureBuilder<DiscoverData>(
            future: _data,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return skeleton;
              if (snap.hasError || snap.data == null) {
                return EmptyState(
                  icon: I.x,
                  title: 'Could not load Discover',
                  message: 'Check your connection and your TMDB key, then try again.',
                  actionLabel: 'Try again',
                  onAction: () => setState(_load),
                  padTop: 28,
                );
              }
              return Entrance(key: ValueKey(filter), child: sections(snap.data!));
            },
          ),
          const H2('Browse by genre', top: 26),
          px(
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 165 / 72,
              children: [
                for (final g in genres)
                  Tap(
                    label: genre == g ? '${g.name}, selected' : 'Browse ${g.name}',
                    selected: genre == g,
                    onTap: () => setState(() {
                      if (genre == g) {
                        genre = null;
                        _genreData = null;
                      } else {
                        genre = g;
                        _genreData = Tmdb.instance.byGenre(g);
                      }
                    }),
                    child: ArtBox(
                      Art(g.hue, g.variant),
                      radius: 16,
                      ridge: false,
                      child: Container(
                        decoration: genre == g ? BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: c.accent, width: 3)) : null,
                        alignment: Alignment.bottomLeft,
                        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                        child: Text(
                          g.name,
                          style: ts(15, w: FontWeight.w700, color: Colors.white).copyWith(
                            shadows: const [Shadow(color: Color(0x80000000), blurRadius: 6, offset: Offset(0, 1))],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (genre != null)
            FutureBuilder<List<Show>>(
              future: _genreData,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) return const Padding(padding: EdgeInsets.only(top: 6), child: PosterRowSkeleton(count: 3));
                final list = (snap.data ?? const <Show>[]).where(_ok).toList();
                if (snap.hasError) {
                  return const EmptyState(icon: I.x, title: 'Could not load this genre', message: 'Check your connection and try again.', padTop: 16);
                }
                if (list.isEmpty) {
                  return EmptyState(icon: I.compass, title: 'Nothing in ${genre!.name}', message: 'No titles match this genre and filter.', padTop: 16);
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [H2('Popular in ${genre!.name}'), row(list)],
                );
              },
            ),
        ],
      ],
    );
  }
}
