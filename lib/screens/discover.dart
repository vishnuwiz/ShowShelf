import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../shell.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';
import 'suggestions.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});
  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  String filter = 'all';

  static const _chips = [('all', 'All'), ('movies', 'Movies'), ('series', 'Series'), ('anime', 'Anime')];
  static const _genres = [('Drama', 205, 2), ('Sci-Fi', 255, 1), ('Thriller', 345, 1), ('Mystery', 268, 0), ('Fantasy', 25, 3), ('Crime', 170, 2)];
  static const _anime = {'with_genres': '16', 'with_original_language': 'ja'};

  /// The sections for the current filter: heading, TMDB list and how it is drawn.
  List<_Section> get _sections => switch (filter) {
    'movies' => const [
      _Section('Trending this week', '/trending/movie/week', movie: true, style: _Style.big),
      _Section('Popular movies', '/movie/popular', movie: true),
      _Section('Top rated', '/movie/top_rated', movie: true, style: _Style.ranked),
    ],
    'series' => const [
      _Section('Trending this week', '/trending/tv/week', movie: false, style: _Style.big),
      _Section('Popular TV series', '/tv/popular', movie: false),
      _Section('Top rated', '/tv/top_rated', movie: false, style: _Style.ranked),
    ],
    'anime' => const [
      _Section('Popular anime', '/discover/tv', params: {..._anime, 'sort_by': 'popularity.desc'}, movie: false, style: _Style.big),
      _Section('Top rated', '/discover/tv', params: {..._anime, 'sort_by': 'vote_average.desc', 'vote_count.gte': '200'}, movie: false, style: _Style.ranked),
    ],
    _ => const [
      _Section('Trending this week', '/trending/all/week', style: _Style.big),
      _Section('Popular movies', '/movie/popular', movie: true),
      _Section('Popular TV series', '/tv/popular', movie: false),
      _Section('Top rated', '/movie/top_rated', movie: true, style: _Style.ranked),
    ],
  };

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final top = MediaQuery.paddingOf(context).top;

    return ListView(
      padding: EdgeInsets.only(top: top + 20, bottom: 32),
      children: [
        BrandHeader(actions: [IconBtn(I.search, label: 'Search', onTap: () => openSearch(context))]),
        const SizedBox(height: 18),
        px(const H1('Discover')),
        px(
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Fresh picks across everything you track', style: ts(14, color: c.sub)),
          ),
        ),
        const SizedBox(height: 16),
        px(
          Segmented(
            labels: [for (final ch in _chips) ch.$2],
            index: _chips.indexWhere((ch) => ch.$1 == filter),
            onTap: (i) => setState(() => filter = _chips[i].$1),
          ),
        ),
        const SizedBox(height: 12),
        PillRow(
          children: [for (final g in _genres) Pill(g.$1, on: false, onTap: () => openSearch(context, g.$1))],
        ),
        if (!Tmdb.instance.enabled)
          const _CatalogueUnavailable()
        else ...[
          if (filter == 'all') const LocalSuggestions(),
          // Re-key on filter so the sections replay their entrance.
          Entrance(
            key: ValueKey(filter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final sec in _sections) _SectionView(sec, key: ValueKey('${sec.path}${sec.params}'))],
            ),
          ),
        ],
      ],
    );
  }
}

enum _Style { big, row, ranked }

class _Section {
  const _Section(this.title, this.path, {this.params = const {}, this.movie, this.style = _Style.row});
  final String title, path;
  final Map<String, String> params;
  final bool? movie;
  final _Style style;
}

/// One Discover section: a skeleton while TMDB answers, the titles once it has,
/// a retry if it failed, and nothing at all when the list is empty.
class _SectionView extends StatefulWidget {
  const _SectionView(this.sec, {super.key});
  final _Section sec;

  @override
  State<_SectionView> createState() => _SectionViewState();
}

class _SectionViewState extends State<_SectionView> {
  late Future<List<Show>> _future = _load();

  Future<List<Show>> _load() => Tmdb.instance.list(widget.sec.path, params: widget.sec.params, movie: widget.sec.movie);

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final sec = widget.sec;
    return FutureBuilder<List<Show>>(
      future: _future,
      builder: (context, snap) {
        final list = snap.data;
        if (snap.connectionState != ConnectionState.done) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              H2(sec.title),
              HRow(
                children: [
                  for (var i = 0; i < 4; i++)
                    Shimmer(
                      width: sec.style == _Style.big ? 152 : (sec.style == _Style.ranked ? 128 : 112),
                      height: sec.style == _Style.big ? 228 : (sec.style == _Style.ranked ? 184 : 168),
                      radius: 16,
                    ),
                ],
              ),
            ],
          );
        }
        if (snap.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              H2(sec.title),
              px(
                Tap(
                  label: 'Could not load ${sec.title}. Try again',
                  onTap: () => setState(() => _future = _load()),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(c, 18),
                    child: Row(
                      children: [
                        Ic(I.alert, size: 20, color: c.sub),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            snap.error is TmdbException ? (snap.error as TmdbException).message : 'Could not load this list.',
                            style: ts(13, color: c.sub, height: 1.35),
                          ),
                        ),
                        Text('Try again', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        }
        if (list == null || list.isEmpty) return const SizedBox.shrink();
        String caption(Show t) => [if (t.r > 0) t.r.toStringAsFixed(1), if (t.year > 0) '${t.year}'].join(' · ');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            H2(sec.title),
            if (sec.style == _Style.ranked)
              HRow(
                gap: 18,
                children: [
                  for (final (i, t) in list.take(10).indexed)
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        PosterCard(t, width: 128, onTap: () => openTitle(context, t.id), caption: caption(t), star: c.sub),
                        Positioned(
                          left: -8,
                          bottom: 30,
                          child: IgnorePointer(
                            child: ExcludeSemantics(
                              child: Text(
                                '${i + 1}',
                                style: hd(56, color: c.accentInk, ls: -.05, height: 1).copyWith(shadows: [Shadow(color: c.bg, blurRadius: 14)]),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              )
            else
              HRow(
                children: [
                  for (final t in list.take(12))
                    PosterCard(
                      t,
                      width: sec.style == _Style.big ? 152 : 112,
                      radius: kRPoster,
                      pop: sec.style == _Style.big,
                      onTap: () => openTitle(context, t.id),
                      caption: caption(t),
                      star: c.sub,
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

/// Shown instead of the catalogue when the app was built without a TMDB key.
class _CatalogueUnavailable extends StatelessWidget {
  const _CatalogueUnavailable();

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: cardDeco(c, 20),
        child: Column(
          children: [
            Ic(I.compass, size: 32, color: c.sub),
            const SizedBox(height: 10),
            Text('The catalogue is not connected', textAlign: TextAlign.center, style: ts(17, w: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              'This build has no TMDB key, so there are no titles to show. Run with --dart-define-from-file=tmdb.json.',
              textAlign: TextAlign.center,
              style: ts(14, color: c.sub, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

