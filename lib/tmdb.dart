import 'dart:async';
import 'dart:convert';
import 'dart:math';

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

/// The catalogue: every title, poster, episode and release date comes from TMDB
/// (https://www.themoviedb.org).
///
/// Give the app a key at build time, and never commit it:
///
///     flutter run --dart-define-from-file=tmdb.json
///
/// Both the short v3 API key and the long v4 "Read Access Token" work. With no key
/// nothing is requested and the catalogue screens say so. Lookups that fail never crash.
///
/// This product uses the TMDB API but is not endorsed or certified by TMDB.
class Tmdb extends ChangeNotifier {
  Tmdb({String key = const String.fromEnvironment('TMDB_API_KEY'), http.Client? client}) : _key = key.trim(), _client = client ?? http.Client();

  /// The app-wide instance. Widgets listen to it and redraw when something arrives.
  /// Tests replace it with one backed by a fake client.
  static Tmdb instance = Tmdb();

  static const _api = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p';

  final String _key;
  final http.Client _client;
  final Map<String, TmdbEpisode> _episodes = {};
  final Map<String, Future<List<Show>>> _lists = {};

  /// Next releases (episodes, seasons, films) for the titles passed to [syncUpcoming], soonest first.
  List<Release> upcoming = const [];

  /// True while [syncUpcoming] is fetching.
  bool upcomingLoading = false;
  String _upcomingFor = '';
  List<Show> _shelf = const [];

  /// True when the last [syncUpcoming] could not reach TMDB for any title, so the calendar can offer a retry.
  bool upcomingFailed = false;

  /// Films and series premiering in the next few months, from TMDB's whole catalogue (not only the shelf).
  List<Release> catalogueUpcoming = const [];
  bool catalogueLoading = false;
  bool catalogueFailed = false;
  bool _catalogueTried = false;

  bool get enabled => _key.isNotEmpty;

  /// The poster URL for [show], or null when TMDB has none.
  String? posterFor(Show show) => show.poster;

  /// A wide backdrop image for [show], or null when TMDB has none.
  String? backdropFor(Show show) => show.backdrop;

  TmdbEpisode? episode(Show show, int season, int ep) => _episodes['${show.id}-$season-$ep'];

  /// Episode name from TMDB, else its number.
  String titleOf(Show show, int season, int ep) {
    final n = episode(show, season, ep)?.name.trim() ?? '';
    return n.isEmpty ? 'Episode $ep' : n;
  }

  /// Episode length in minutes from TMDB, or null when TMDB does not know it.
  int? minutesOf(Show show, int season, int ep) {
    final m = episode(show, season, ep)?.runtime ?? show.epRun;
    return m > 0 ? m : null;
  }

  /// A page of titles from a TMDB list endpoint, such as `/trending/all/week` or `/movie/popular`.
  /// [movie] says what the endpoint returns; null means mixed results that carry a media_type.
  /// Results are kept for the session unless [fresh] asks for a new request. Throws [TmdbException] when TMDB cannot answer.
  Future<List<Show>> list(String path, {Map<String, String> params = const {}, bool? movie, bool fresh = false}) {
    if (!enabled) return Future.error(TmdbException('No TMDB API key. Run with --dart-define-from-file=tmdb.json to load the catalogue.'));
    final key = '$path?${(params.entries.map((e) => '${e.key}=${e.value}').toList()..sort()).join('&')}';
    if (fresh) _lists.remove(key);
    return _lists[key] ??= () async {
      Map<String, dynamic>? j;
      try {
        j = await _get(path, params);
      } catch (e) {
        debugPrint('TMDB: $path failed: $e');
      }
      if (j == null) {
        _lists.remove(key); // let the next visit try again
        throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your connection.');
      }
      return [
        for (final r in ((j['results'] as List?) ?? const []).whereType<Map>())
          if (r['id'] is num && (movie != null || r['media_type'] == 'movie' || r['media_type'] == 'tv'))
            _remember(_summary(r, isMovie: movie ?? r['media_type'] == 'movie')),
      ];
    }();
  }

  /// Titles TMDB recommends alongside [show].
  Future<List<Show>> similar(Show show) =>
      list('/${show.isMovie ? 'movie' : 'tv'}/${show.id.substring(1)}/recommendations', movie: show.isMovie);

  /// Fetches the next release of every title in [shows]: the next episode of a series and the
  /// release date of a film that is not out yet. Does nothing when the set of titles is unchanged.
  Future<void> syncUpcoming(Iterable<Show> shows, {bool force = false}) async {
    final list = shows.where((s) => s.isRemote).toList();
    _shelf = list;
    final key = (list.map((s) => s.id).toList()..sort()).join(',');
    if (!enabled || (key == _upcomingFor && !force)) return;
    _upcomingFor = key;
    upcomingLoading = true;
    notifyListeners();
    final found = <Release>[];
    var answered = 0;
    await Future.wait(list.map((s) async {
      try {
        final r = await _nextRelease(s, onAnswer: () => answered++);
        if (r != null) found.add(r);
      } catch (e) {
        debugPrint('TMDB: no release date for ${s.title}: $e');
      }
    }));
    if (key != _upcomingFor) return; // the library changed while this ran
    upcoming = found..sort((a, b) => a.d.compareTo(b.d));
    upcomingFailed = list.isNotEmpty && answered == 0;
    upcomingLoading = false;
    notifyListeners();
  }

  /// Loads films and series premiering from the start of this month to the end of the month three
  /// ahead (the span the calendar can show). Runs once per session unless [force] is set.
  Future<void> loadCatalogueUpcoming({bool force = false}) async {
    if (!enabled || catalogueLoading || (_catalogueTried && !force)) return;
    _catalogueTried = true;
    catalogueLoading = true;
    catalogueFailed = false;
    notifyListeners();
    final from = DateTime(today.year, today.month, 1);
    final to = DateTime(today.year, today.month + 4, 0);
    final movieQ = {
      'primary_release_date.gte': isoDate(from),
      'primary_release_date.lte': isoDate(to),
      'sort_by': 'popularity.desc',
      'include_adult': 'false',
    };
    final tvQ = {'first_air_date.gte': isoDate(from), 'first_air_date.lte': isoDate(to), 'sort_by': 'popularity.desc'};
    final found = <String, Release>{};
    var answered = 0;
    Future<void> page(String path, Map<String, String> q, int n, {required bool movie}) async {
      try {
        final j = await _get(path, {...q, 'page': '$n'});
        if (j == null) return;
        answered++;
        for (final r in ((j['results'] as List?) ?? const []).whereType<Map>()) {
          if (r['id'] is! num) continue;
          final d = DateTime.tryParse('${(movie ? r['release_date'] : r['first_air_date']) ?? ''}');
          if (d == null) continue;
          final day = DateTime(d.year, d.month, d.day);
          if (day.isBefore(from) || day.isAfter(to)) continue;
          final show = _remember(_summary(r, isMovie: movie));
          found['${show.id}$day'] = Release(day, show.id, movie ? 'In cinemas' : 'Series premiere', movie ? RelType.movie : RelType.season);
        }
      } catch (e) {
        debugPrint('TMDB: upcoming $path page $n failed: $e');
      }
    }

    await Future.wait([
      for (var n = 1; n <= 3; n++) page('/discover/movie', movieQ, n, movie: true),
      for (var n = 1; n <= 2; n++) page('/discover/tv', tvQ, n, movie: false),
    ]);
    catalogueUpcoming = found.values.toList()..sort((a, b) => a.d.compareTo(b.d));
    catalogueFailed = answered == 0;
    if (catalogueFailed) _catalogueTried = false; // the next visit may try again
    catalogueLoading = false;
    notifyListeners();
  }

  /// Everything the calendar shows: the shelf's next episodes first, then the catalogue's premieres.
  /// A title on the shelf is not listed twice for the same day.
  List<Release> get calendar {
    final mine = {for (final r in upcoming) r.key};
    return [...upcoming, for (final r in catalogueUpcoming) if (!mine.contains(r.key) && !upcoming.any((u) => u.id == r.id && u.d == r.d)) r]
      ..sort((a, b) => a.d.compareTo(b.d));
  }

  /// Ids of the titles whose releases came from the shelf.
  Set<String> get shelfIds => {for (final s in _shelf) s.id};

  /// Tries every calendar request again.
  Future<void> refreshCalendar() async {
    await Future.wait([syncUpcoming(_shelf, force: true), loadCatalogueUpcoming(force: true)]);
  }

  /// Random films and series the person has not seen before: a random page of well-rated titles,
  /// different on each call. Titles whose id is in [exclude] are left out.
  Future<List<Show>> randomPicks({Set<String> exclude = const {}, Random? rng}) async {
    final r = rng ?? Random();
    // A few hundred decent titles deep, so the picks feel fresh without being obscure.
    final q = {'sort_by': 'popularity.desc', 'vote_count.gte': '500', 'vote_average.gte': '6.5', 'include_adult': 'false'};
    final results = await Future.wait([
      list('/discover/movie', params: {...q, 'page': '${1 + r.nextInt(25)}'}, movie: true, fresh: true).then<List<Show>?>((v) => v).catchError((_) => null),
      list('/discover/tv', params: {...q, 'page': '${1 + r.nextInt(15)}'}, movie: false, fresh: true).then<List<Show>?>((v) => v).catchError((_) => null),
    ]);
    if (results.every((x) => x == null)) throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your connection.');
    final pool = [
      for (final l in results) ...?l,
    ].where((t) => !exclude.contains(t.id) && t.poster != null).toList()..shuffle(r);
    return pool.take(12).toList();
  }

  Future<Release?> _nextRelease(Show s, {void Function()? onAnswer}) async {
    final j = await _get('/${s.isMovie ? 'movie' : 'tv'}/${s.id.substring(1)}');
    if (j == null) return null;
    onAnswer?.call();
    if (s.isMovie) {
      final d = DateTime.tryParse('${j['release_date'] ?? ''}');
      return d != null && !d.isBefore(today) ? Release(d, s.id, 'Release day', RelType.movie) : null;
    }
    final next = j['next_episode_to_air'];
    if (next is! Map) return null;
    final d = DateTime.tryParse('${next['air_date'] ?? ''}');
    final sn = next['season_number'], en = next['episode_number'];
    if (d == null || sn is! num || en is! num) return null;
    return Release(d, s.id, 'Season $sn · Episode $en', en == 1 ? RelType.season : RelType.ep);
  }

  /// Movies, series and people matching [query]. Throws [TmdbException] when TMDB cannot answer.
  Future<SearchResults> search(String query) async {
    final j = await _get('/search/multi', {'query': query, 'include_adult': 'false'});
    if (j == null) throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your API key and connection.');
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
    final runs = ((j['episode_run_time'] as List?) ?? const []).whereType<num>();
    final last = j['last_episode_to_air'];
    final epRun = runs.isNotEmpty ? runs.first.toInt() : (last is Map && last['runtime'] is num ? (last['runtime'] as num).toInt() : 0);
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
        castNames: cast,
        dir: dir ?? '',
        syn: overview.isEmpty ? s.syn : overview,
        run: isMovie ? ((j['runtime'] as num?)?.toInt() ?? 0) : 0,
        seasons: isMovie ? const [] : (seasons.isEmpty ? const [1] : seasons),
        poster: s.poster,
        backdrop: s.backdrop,
        detailed: true,
        epRun: isMovie ? 0 : epRun,
      ),
    );
    if (!isMovie) unawaited(loadEpisodes(full));
    return full;
  }

  final Set<String> _episodesTried = {};

  /// Loads episode names, runtimes and stills for every season of [show], once per session.
  Future<void> loadEpisodes(Show show) async {
    if (!enabled || show.isMovie || !show.isRemote || !_episodesTried.add(show.id)) return;
    await _loadSeasons(show, int.parse(show.id.substring(1)));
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
      dir: '',
      syn: (r['overview'] as String?) ?? '',
      poster: pp is String ? '$_img/w500$pp' : null,
      backdrop: bp is String ? '$_img/w780$bp' : null,
    );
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

  /// Why the last request failed, in words a person can act on. Null after a success.
  String? lastProblem;

  /// Some networks reset TLS connections to TMDB at random, and a burst of parallel
  /// requests makes it worse. So requests run a few at a time and are retried.
  static const _maxParallel = 3;
  static const _attempts = 4;
  int _running = 0;
  final _waiting = <Completer<void>>[];
  Duration retryDelay = const Duration(milliseconds: 500);

  Future<void> _acquire() async {
    if (_running < _maxParallel) {
      _running++;
      return;
    }
    final c = Completer<void>();
    _waiting.add(c);
    await c.future;
  }

  void _release() {
    if (_waiting.isNotEmpty) {
      _waiting.removeAt(0).complete();
    } else {
      _running--;
    }
  }

  Future<Map<String, dynamic>?> _get(String path, [Map<String, String> params = const {}]) async {
    final q = {...params, if (_isV3) 'api_key': _key};
    final uri = Uri.parse('$_api$path').replace(queryParameters: q.isEmpty ? null : q);
    await _acquire();
    try {
      http.Response? res;
      for (var attempt = 1; attempt <= _attempts; attempt++) {
        try {
          res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 12));
          break;
        } on TimeoutException {
          lastProblem = 'TMDB did not answer in time. Some mobile networks block TMDB. Try Wi-Fi, another network, or set Private DNS to dns.google.';
          debugPrint('TMDB: $path timed out (attempt $attempt)');
        } catch (e) {
          var why = e.toString().split('\n').first;
          if (why.length > 160) why = '${why.substring(0, 160)}…';
          lastProblem = 'Could not reach TMDB. Check your connection. Some networks block TMDB; try Wi-Fi, another network, or set Private DNS to dns.google.\n\nDetail: $why';
          debugPrint('TMDB: $path failed (attempt $attempt): $e');
        }
        if (attempt < _attempts) await Future<void>.delayed(retryDelay * attempt);
      }
      if (res == null) return null;
      return _read(path, res);
    } finally {
      _release();
    }
  }

  Map<String, dynamic>? _read(String path, http.Response res) {
    if (res.statusCode != 200) {
      lastProblem = switch (res.statusCode) {
        401 => 'TMDB rejected the API key. Check the key in tmdb.json.',
        429 => 'TMDB is rate limiting this app. Try again in a moment.',
        final n => 'TMDB answered with error $n.',
      };
      debugPrint('TMDB: $path answered ${res.statusCode}${res.statusCode == 401 ? ' (check your API key)' : ''}');
      return null;
    }
    lastProblem = null;
    final body = jsonDecode(res.body);
    return body is Map<String, dynamic> ? body : null;
  }

  // v3 keys are short hex strings sent as ?api_key=; v4 tokens are JWTs sent as a bearer header.
  bool get _isV3 => !_key.contains('.');
  Map<String, String> get _headers => _isV3 ? const {} : {'Authorization': 'Bearer $_key', 'accept': 'application/json'};
}
