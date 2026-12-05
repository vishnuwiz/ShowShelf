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

/// What the Discover screen shows. Every row comes straight from TMDB.
class DiscoverData {
  const DiscoverData({required this.trending, required this.movies, required this.series, required this.topRated});
  final List<Show> trending, movies, series, topRated;
  bool get isEmpty => trending.isEmpty && movies.isEmpty && series.isEmpty && topRated.isEmpty;
}

/// A genre tile on Discover, with its TMDB genre ids (TV uses different ids; null = none).
class Genre {
  const Genre(this.name, this.movieId, this.tvId, this.hue, this.variant);
  final String name;
  final int movieId;
  final int? tvId;
  final int hue, variant; // painted tile colour
}

const genres = [
  Genre('Drama', 18, 18, 205, 2),
  Genre('Sci-Fi', 878, 10765, 255, 1),
  Genre('Thriller', 53, null, 345, 1),
  Genre('Mystery', 9648, 9648, 268, 0),
  Genre('Fantasy', 14, 10765, 25, 3),
  Genre('Crime', 80, 80, 170, 2),
];

class TmdbException implements Exception {
  TmdbException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _genreNames = {
  28: 'Action', 12: 'Adventure', 16: 'Animation', 35: 'Comedy', 80: 'Crime', 99: 'Documentary', 18: 'Drama', 10751: 'Family', 14: 'Fantasy',
  36: 'History', 27: 'Horror', 10402: 'Music', 9648: 'Mystery', 10749: 'Romance', 878: 'Sci-Fi', 10770: 'TV Movie', 53: 'Thriller',
  10752: 'War', 37: 'Western', 10759: 'Action', 10762: 'Kids', 10763: 'News', 10764: 'Reality', 10765: 'Sci-Fi', 10766: 'Soap', 10767: 'Talk', 10768: 'War',
};

/// Movies, series, posters and episode details from TMDB (https://www.themoviedb.org).
///
/// Give the app a key at build time, and never commit it:
///
///     flutter run --dart-define-from-file=tmdb.json
///
/// Both the short v3 API key and the long v4 "Read Access Token" work. With no key
/// nothing is requested and the app shows empty states that say so.
///
/// This product uses the TMDB API but is not endorsed or certified by TMDB.
class Tmdb extends ChangeNotifier {
  Tmdb({String key = const String.fromEnvironment('TMDB_API_KEY'), http.Client? client}) : _key = key.trim(), _client = client ?? http.Client();

  /// The app-wide instance. Widgets listen to it and redraw when episode details arrive.
  static final Tmdb instance = Tmdb();

  static const _api = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p';

  final String _key;
  final http.Client _client;
  final Map<String, TmdbEpisode> _episodes = {};

  bool get enabled => _key.isNotEmpty;

  String? posterFor(Show show) => show.poster;
  String? backdropFor(Show show) => show.backdrop;

  TmdbEpisode? episode(Show show, int season, int ep) => _episodes['${show.id}-$season-$ep'];

  /// Episode name from TMDB, else plain numbering.
  String titleOf(Show show, int season, int ep) {
    final n = episode(show, season, ep)?.name.trim() ?? '';
    return n.isEmpty ? 'Episode $ep' : n;
  }

  /// Episode length in minutes when TMDB knows it, else null.
  int? minutesOf(Show show, int season, int ep) {
    final m = episode(show, season, ep)?.runtime ?? (show.epRun > 0 ? show.epRun : null);
    return m;
  }

  // ---- browsing ----

  /// Rows for the Discover screen.
  Future<DiscoverData> discover() async {
    final r = await Future.wait([
      _list('/trending/all/week'),
      _list('/movie/popular', forceMovie: true),
      _list('/tv/popular', forceMovie: false),
      _list('/movie/top_rated', forceMovie: true),
    ]);
    return DiscoverData(trending: r[0], movies: r[1], series: r[2], topRated: r[3]);
  }

  /// This week's trending movies and series.
  Future<List<Show>> trending() => _list('/trending/all/week');

  /// Popular titles in one genre, movies and series together.
  Future<List<Show>> byGenre(Genre g) async {
    final r = await Future.wait([
      _list('/discover/movie', forceMovie: true, params: {'with_genres': '${g.movieId}', 'sort_by': 'popularity.desc'}),
      if (g.tvId != null) _list('/discover/tv', forceMovie: false, params: {'with_genres': '${g.tvId}', 'sort_by': 'popularity.desc'}),
    ]);
    return [for (final l in r) ...l];
  }

  Future<List<Show>> _list(String path, {bool? forceMovie, Map<String, String> params = const {}}) async {
    final j = await _get(path, params);
    if (j == null) throw TmdbException('TMDB could not answer. Check your API key and connection.');
    return _shows(j, forceMovie: forceMovie);
  }

  List<Show> _shows(Map<String, dynamic> j, {bool? forceMovie}) {
    final out = <Show>[];
    for (final r in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      final type = forceMovie == null ? r['media_type'] : (forceMovie ? 'movie' : 'tv');
      if ((type == 'movie' || type == 'tv') && r['id'] is num) out.add(_remember(_summary(r, isMovie: type == 'movie')));
    }
    return out;
  }

  // ---- search ----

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

  // ---- details ----

  /// Loads runtime, cast, director or creator, the next release date and the episode
  /// count of every season. Episode names and stills follow in the background.
  /// Returns [s] unchanged when it cannot. [force] reloads a title that already has details.
  Future<Show> details(Show s, {bool force = false}) async {
    if (!s.isRemote || (s.detailed && !force) || !enabled) return s;
    final isMovie = s.isMovie;
    final tid = int.parse(s.id.substring(1));
    final j = await _get(isMovie ? '/movie/$tid' : '/tv/$tid', {'append_to_response': isMovie ? 'credits,similar' : 'credits'});
    if (j == null) return s;
    final credits = j['credits'] is Map ? j['credits'] as Map : const {};
    final cast = [for (final c in ((credits['cast'] as List?) ?? const []).whereType<Map>().take(6)) if (c['name'] is String) c['name'] as String];
    final crew = ((credits['crew'] as List?) ?? const []).whereType<Map>();
    final String? dir = isMovie
        ? crew.where((c) => c['job'] == 'Director').map((c) => c['name']).whereType<String>().firstOrNull
        : ((j['created_by'] as List?) ?? const []).whereType<Map>().map((c) => c['name']).whereType<String>().firstOrNull;
    final genreList = ((j['genres'] as List?) ?? const []).whereType<Map>().toList();
    final seasons = [
      for (final x in ((j['seasons'] as List?) ?? const []).whereType<Map>())
        if (x['season_number'] is num && (x['season_number'] as num) > 0 && x['episode_count'] is num && (x['episode_count'] as num) > 0) (x['episode_count'] as num).toInt(),
    ];
    final anime = !isMovie && genreList.any((g) => g['id'] == 16) && j['original_language'] == 'ja';
    final overview = (j['overview'] as String?)?.trim() ?? '';

    var epRun = 0;
    DateTime? next;
    var nextLabel = '';
    if (isMovie) {
      final d = DateTime.tryParse((j['release_date'] as String?) ?? '');
      if (d != null && !d.isBefore(today)) {
        next = d;
        nextLabel = 'In cinemas';
      }
    } else {
      final runs = ((j['episode_run_time'] as List?) ?? const []).whereType<num>().where((n) => n > 0);
      final last = j['last_episode_to_air'];
      epRun = runs.isNotEmpty
          ? runs.first.toInt()
          : (last is Map && last['runtime'] is num ? (last['runtime'] as num).toInt() : 0);
      final ne = j['next_episode_to_air'];
      if (ne is Map) {
        final d = DateTime.tryParse((ne['air_date'] as String?) ?? '');
        if (d != null) {
          next = d;
          nextLabel = 'Season ${ne['season_number']} · Episode ${ne['episode_number']}';
        }
      }
    }
    final similar = isMovie ? _shows(j['similar'] is Map ? Map<String, dynamic>.from(j['similar'] as Map) : const {}, forceMovie: true).take(10).toList() : const <Show>[];

    final full = _remember(
      Show(
        id: s.id,
        kind: isMovie ? Kind.movie : (anime ? Kind.anime : Kind.series),
        title: s.title,
        pt: s.pt,
        year: s.year,
        genre: genreList.isNotEmpty && genreList.first['name'] is String ? genreList.first['name'] as String : s.genre,
        r: s.r,
        h: s.h,
        v: s.v,
        castNames: cast,
        dir: dir ?? '',
        syn: overview.isEmpty ? s.syn : overview,
        run: isMovie ? ((j['runtime'] as num?)?.toInt() ?? 0) : 0,
        epRun: epRun,
        seasons: isMovie ? const [] : (seasons.isEmpty ? const [1] : seasons),
        poster: s.poster,
        backdrop: s.backdrop,
        similar: similar,
        nextDate: next,
        nextLabel: nextLabel,
        detailed: true,
      ),
      force: true,
    );
    if (!isMovie) unawaited(_loadSeasons(full, tid));
    return full;
  }

  /// Reloads the release dates and details of titles the person is tracking.
  Future<void> refresh(Iterable<Show> shows) async {
    if (!enabled) return;
    for (final s in shows.where((s) => s.isRemote).toList()) {
      try {
        await details(s, force: true);
      } catch (e) {
        debugPrint('TMDB refresh failed for ${s.title}: $e');
      }
    }
    notifyListeners();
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

  Show _remember(Show s, {bool force = false}) {
    // Never replace a title that already has its details with a bare summary.
    final old = remoteShows[s.id];
    if (!force && old != null && old.detailed && !s.detailed) return old;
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
      genre: ids.isNotEmpty ? (_genreNames[ids.first] ?? '') : '',
      r: ((r['vote_average'] as num?) ?? 0).toDouble(),
      h: (tid * 37) % 360,
      v: tid % 4,
      dir: '',
      syn: (r['overview'] as String?) ?? '',
      poster: pp is String ? '$_img/w500$pp' : null,
      backdrop: bp is String ? '$_img/w780$bp' : null,
    );
  }

  Future<Map<String, dynamic>?> _get(String path, [Map<String, String> params = const {}]) async {
    final q = {...params, 'language': 'en-US', if (_isV3) 'api_key': _key};
    final uri = Uri.parse('$_api$path').replace(queryParameters: q);
    final res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      debugPrint('TMDB: $path answered ${res.statusCode}${res.statusCode == 401 ? ' (check your API key)' : ''}');
      return null;
    }
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    return body is Map<String, dynamic> ? body : null;
  }

  // v3 keys are short hex strings sent as ?api_key=; v4 tokens are JWTs sent as a bearer header.
  bool get _isV3 => !_key.contains('.');
  Map<String, String> get _headers => _isV3 ? const {} : {'Authorization': 'Bearer $_key', 'accept': 'application/json'};
}
