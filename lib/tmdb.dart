import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'data.dart';

/// One episode as TMDB describes it.
class TmdbEpisode {
  const TmdbEpisode({required this.name, this.overview = '', this.runtime, this.still});
  final String name, overview;
  final int? runtime; // minutes, when TMDB has it
  final String? still; // full image URL
}

class SearchResults {
  const SearchResults(this.movies, this.series, this.people);
  final List<Show> movies, series;
  final List<String> people;
}

class TmdbException implements Exception {
  TmdbException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _genres = {
  28: 'Action', 12: 'Adventure', 16: 'Animation', 35: 'Comedy', 80: 'Crime', 99: 'Documentary', 18: 'Drama', 10751: 'Family', 14: 'Fantasy',
  36: 'History', 27: 'Horror', 10402: 'Music', 9648: 'Mystery', 10749: 'Romance', 878: 'Sci-Fi', 10770: 'TV Movie', 53: 'Thriller',
  10752: 'War', 37: 'Western', 10759: 'Action', 10762: 'Kids', 10763: 'News', 10764: 'Reality', 10765: 'Sci-Fi', 10766: 'Soap', 10767: 'Talk', 10768: 'War',
};

/// Real artwork and episode details from TMDB (https://www.themoviedb.org).
///
/// Give the app a key at build time, and never commit it:
///
///     flutter run --dart-define-from-file=tmdb.json
///
/// Both the short v3 API key and the long v4 "Read Access Token" work. With no key
/// nothing is requested and the painted art and built-in episode names are used, so
/// the app works offline. Every lookup that fails also falls back, never crashes.
///
/// This product uses the TMDB API but is not endorsed or certified by TMDB.
class Tmdb extends ChangeNotifier {
  Tmdb({String key = const String.fromEnvironment('TMDB_API_KEY'), http.Client? client}) : _key = key.trim(), _client = client ?? http.Client();

  /// The app-wide instance. Widgets listen to it and redraw when something arrives.
  static final Tmdb instance = Tmdb();

  static const _api = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p';

  final String _key;
  final http.Client _client;
  final Map<String, String> _posters = {}, _backdrops = {};
  final Map<String, TmdbEpisode> _episodes = {};
  final Set<String> _tried = {};
  bool _started = false;

  bool get enabled => _key.isNotEmpty;

  /// The poster URL for [show]: TMDB's if it has arrived, otherwise [Show.poster].
  String? posterFor(Show show) => _posters[show.id] ?? show.poster;

  /// A wide backdrop image for [show], or null until TMDB has one.
  String? backdropFor(Show show) => _backdrops[show.id] ?? show.backdrop;

  TmdbEpisode? episode(Show show, int season, int ep) => _episodes['${show.id}-$season-$ep'];

  /// Episode name from TMDB, else the built-in one.
  String titleOf(Show show, int season, int ep) {
    final n = episode(show, season, ep)?.name.trim() ?? '';
    return n.isEmpty ? epTitle(show, season, ep) : n;
  }

  /// Episode length from TMDB, else the built-in estimate.
  int minutesOf(Show show, int season, int ep) => episode(show, season, ep)?.runtime ?? epMin(show, season, ep);

  /// Looks up every title once. Safe to call repeatedly; failures leave the painted art.
  Future<void> loadAll([Iterable<Show> shows = titles]) async {
    if (!enabled) {
      debugPrint('TMDB: no TMDB_API_KEY, so painted posters are used. Run with --dart-define-from-file=tmdb.json to load real artwork.');
      return;
    }
    if (_started) return;
    _started = true;
    await Future.wait(shows.map(load));
    debugPrint('TMDB: loaded ${_posters.length} posters and ${_episodes.length} episodes.');
  }

  /// Movies, series and people matching [query]. Throws [TmdbException] when TMDB cannot answer.
  Future<SearchResults> search(String query) async {
    final j = await _get('/search/multi', {'query': query, 'include_adult': 'false'});
    if (j == null) throw TmdbException('TMDB could not answer. Check your API key and connection.');
    final movies = <Show>[], series = <Show>[], people = <String>[];
    for (final r in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      switch (r['media_type']) {
        case 'movie':
          movies.add(_remember(_summary(r, isMovie: true)));
        case 'tv':
          series.add(_remember(_summary(r, isMovie: false)));
        case 'person':
          final n = r['name'];
          if (n is String && people.length < 5) people.add(n);
      }
    }
    return SearchResults(movies, series, people);
  }

  /// Loads runtime, cast, director or creator and the episode count of every season for a searched title.
  /// Episode names and stills follow in the background. Returns [s] unchanged when it cannot.
  Future<Show> details(Show s) async {
    if (!s.isRemote || s.detailed || !enabled) return s;
    final isMovie = s.isMovie;
    final tid = int.parse(s.id.substring(1));
    final j = await _get(isMovie ? '/movie/$tid' : '/tv/$tid', {'append_to_response': 'credits'});
    if (j == null) return s;
    final credits = j['credits'] is Map ? j['credits'] as Map : const {};
    final cast = [for (final c in ((credits['cast'] as List?) ?? const []).whereType<Map>().take(6)) if (c['name'] is String) c['name'] as String];
    final crew = ((credits['crew'] as List?) ?? const []).whereType<Map>();
    final String? dir = isMovie
        ? crew.where((c) => c['job'] == 'Director').map((c) => c['name']).whereType<String>().firstOrNull
        : ((j['created_by'] as List?) ?? const []).whereType<Map>().map((c) => c['name']).whereType<String>().firstOrNull;
    final genres = ((j['genres'] as List?) ?? const []).whereType<Map>().toList();
    final seasons = [
      for (final x in ((j['seasons'] as List?) ?? const []).whereType<Map>())
        if (x['season_number'] is num && (x['season_number'] as num) > 0 && x['episode_count'] is num && (x['episode_count'] as num) > 0) (x['episode_count'] as num).toInt(),
    ];
    final anime = !isMovie && genres.any((g) => g['id'] == 16) && j['original_language'] == 'ja';
    final overview = (j['overview'] as String?)?.trim() ?? '';
    final full = _remember(
      Show(
        id: s.id,
        kind: isMovie ? Kind.movie : (anime ? Kind.anime : Kind.series),
        title: s.title,
        pt: s.pt,
        year: s.year,
        genre: genres.isNotEmpty && genres.first['name'] is String ? genres.first['name'] as String : s.genre,
        r: s.r,
        h: s.h,
        v: s.v,
        cast: const [],
        castNames: cast,
        dir: dir ?? '',
        syn: overview.isEmpty ? s.syn : overview,
        run: isMovie ? ((j['runtime'] as num?)?.toInt() ?? 0) : 0,
        seasons: isMovie ? const [] : (seasons.isEmpty ? const [1] : seasons),
        poster: s.poster,
        backdrop: s.backdrop,
        detailed: true,
      ),
    );
    if (!isMovie) unawaited(_loadSeasons(full, tid));
    return full;
  }

  Future<void> _loadSeasons(Show show, int tvId) async {
    try {
      for (var s = 1; s <= show.seasons.length; s++) {
        await _loadSeason(show, s, tvId);
      }
    } catch (e) {
      debugPrint('TMDB episodes failed for ${show.title}: $e');
    }
  }

  Show _remember(Show s) {
    // Never replace a title that already has its details.
    final old = remoteShows[s.id];
    if (old != null && old.detailed && !s.detailed) return old;
    return remoteShows[s.id] = s;
  }

  Show _summary(Map r, {required bool isMovie}) {
    final tid = (r['id'] as num).toInt();
    final title = ((isMovie ? r['title'] : r['name']) as String?) ?? 'Untitled';
    final date = ((isMovie ? r['release_date'] : r['first_air_date']) as String?) ?? '';
    final ids = ((r['genre_ids'] as List?) ?? const []).whereType<int>().toList();
    final anime = !isMovie && ids.contains(16) && r['original_language'] == 'ja';
    final pp = r['poster_path'], bp = r['backdrop_path'];
    return Show(
      id: '${isMovie ? 'm' : 't'}$tid',
      kind: isMovie ? Kind.movie : (anime ? Kind.anime : Kind.series),
      title: title,
      pt: title,
      year: date.length >= 4 ? int.tryParse(date.substring(0, 4)) ?? 0 : 0,
      genre: ids.isNotEmpty ? (_genres[ids.first] ?? '') : '',
      r: ((r['vote_average'] as num?) ?? 0).toDouble(),
      h: (tid * 37) % 360,
      v: tid % 4,
      cast: const [],
      dir: '',
      syn: (r['overview'] as String?) ?? '',
      poster: pp is String ? '$_img/w500$pp' : null,
      backdrop: bp is String ? '$_img/w780$bp' : null,
    );
  }

  Future<void> load(Show show) async {
    if (!enabled || !_tried.add(show.id)) return;
    try {
      final hit = await _find(show);
      if (hit == null) {
        debugPrint('TMDB: no match for ${show.title}');
        return;
      }
      _posters[show.id] = '$_img/w500${hit.poster}';
      if (hit.backdrop != null) _backdrops[show.id] = '$_img/w780${hit.backdrop}';
      notifyListeners();
      if (!show.isMovie && hit.id != null) {
        for (var s = 1; s <= show.seasons.length; s++) {
          await _loadSeason(show, s, hit.id!);
        }
      }
    } catch (e) {
      debugPrint('TMDB lookup failed for ${show.title}: $e');
    }
  }

  Future<void> _loadSeason(Show show, int season, int tvId) async {
    final j = await _get('/tv/$tvId/season/$season');
    final list = j?['episodes'];
    if (list is! List) return;
    for (final raw in list) {
      if (raw is! Map) continue;
      final n = raw['episode_number'];
      final name = raw['name'];
      if (n is! int || name is! String) continue;
      final still = raw['still_path'];
      final runtime = raw['runtime'];
      _episodes['${show.id}-$season-$n'] = TmdbEpisode(
        name: name,
        overview: (raw['overview'] as String?)?.trim() ?? '',
        runtime: runtime is num && runtime > 0 ? runtime.toInt() : null,
        still: still is String ? '$_img/w300$still' : null,
      );
    }
    notifyListeners();
  }

  Future<_Hit?> _find(Show show) async {
    final tv = !show.isMovie;
    // Anime and series are TV on TMDB. Try the full title first, then the part before a colon.
    final names = {show.title, show.title.split(':').first.trim()};
    _Hit? nearest; // first result with a poster for the right year, if no title matches exactly
    for (final name in names) {
      for (final withYear in [true, false]) {
        final j = await _get('/search/${tv ? 'tv' : 'movie'}', {
          'query': name,
          'include_adult': 'false',
          if (withYear) (tv ? 'first_air_date_year' : 'primary_release_year'): '${show.year}',
        });
        if (j == null) return null; // bad key or rate limit: stop trying
        final results = ((j['results'] as List?) ?? const []).whereType<Map>();
        if (withYear && nearest == null) {
          for (final r in results) {
            final poster = r['poster_path'];
            if (poster is String) {
              final bd = r['backdrop_path'], id = r['id'];
              nearest = _Hit(id is int ? id : null, poster, bd is String ? bd : null);
              break;
            }
          }
        }
        for (final r in results) {
          final poster = r['poster_path'];
          if (poster is String && _sameTitle(name, '${r[tv ? 'name' : 'title'] ?? ''}')) {
            final bd = r['backdrop_path'];
            final id = r['id'];
            return _Hit(id is int ? id : null, poster, bd is String ? bd : null);
          }
        }
      }
    }
    return nearest;
  }

  Future<Map<String, dynamic>?> _get(String path, [Map<String, String> params = const {}]) async {
    final q = {...params, if (_isV3) 'api_key': _key};
    final uri = Uri.parse('$_api$path').replace(queryParameters: q.isEmpty ? null : q);
    final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      debugPrint('TMDB: $path answered ${res.statusCode}${res.statusCode == 401 ? ' (check your API key)' : ''}');
      return null;
    }
    final body = jsonDecode(res.body);
    return body is Map<String, dynamic> ? body : null;
  }

  // v3 keys are short hex strings sent as ?api_key=; v4 tokens are JWTs sent as a bearer header.
  bool get _isV3 => !_key.contains('.');
  Map<String, String> get _headers => _isV3 ? const {} : {'Authorization': 'Bearer $_key', 'accept': 'application/json'};

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Guards against a wrong poster: the result must have the same title as the search.
  static bool _sameTitle(String a, String b) => _norm(a) == _norm(b);
}

class _Hit {
  const _Hit(this.id, this.poster, this.backdrop);
  final int? id;
  final String poster;
  final String? backdrop;
}
