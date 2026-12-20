import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'data.dart';
import 'region.dart';

/// One episode as TMDB describes it.
class TmdbEpisode {
  const TmdbEpisode({
    required this.name,
    this.overview = '',
    this.runtime,
    this.still,
    this.airDate,
    this.rating,
    this.votes = 0,
    this.directors = const [],
    this.writers = const [],
    this.guests = const [],
  });
  final String name, overview;
  final int? runtime; // minutes, when TMDB has it
  final String? still; // full image URL
  final DateTime? airDate;
  final double? rating; // out of 10, when anyone has voted
  final int votes;
  final List<String> directors, writers, guests; // guests: guest stars, in billing order
}

/// One user review of a title, as TMDB has it.
class TmdbReview {
  const TmdbReview({required this.author, required this.content, this.rating, this.date, this.url});
  final String author, content;
  final double? rating; // out of 10, when the reviewer gave one
  final DateTime? date;
  final String? url; // the review on themoviedb.org

  /// The text with line endings normalised and runs of blank lines collapsed.
  static String tidy(String raw) => raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// A trailer (or, failing that, a teaser) on YouTube.
class Trailer {
  const Trailer({required this.key, required this.name, this.teaser = false});
  final String key, name;
  final bool teaser;

  /// The watch page. It opens the YouTube app on a phone and the site in a browser.
  Uri get uri => Uri.https('www.youtube.com', '/watch', {'v': key});
}

/// One service that carries a title.
class WatchProvider {
  const WatchProvider({required this.name, this.logo});
  final String name;
  final String? logo; // full image URL
}

/// Where a title can be watched in one country. TMDB supplies this; the data comes from JustWatch.
class WatchProviders {
  const WatchProviders({required this.region, this.stream = const [], this.free = const [], this.rent = const [], this.buy = const []});
  final String region; // two-letter country code
  final List<WatchProvider> stream, free, rent, buy;
  bool get isEmpty => stream.isEmpty && free.isEmpty && rent.isEmpty && buy.isEmpty;
}

class SearchResults {
  const SearchResults(this.movies, this.series, this.people, [this.found = const []]);
  final List<Show> movies, series;
  final List<String> people;

  /// The same people as [people], with their TMDB ids so a result can open their page.
  final List<Person> found;
}

/// One title a person worked on, and the part they had in it.
class PersonCredit {
  const PersonCredit({required this.show, required this.role, this.date});
  final Show show;
  final String role; // the character, or the job such as Director
  final DateTime? date; // release or first air date, when TMDB has it
}

/// A person's page: who they are and everything they are credited on.
class PersonPage {
  const PersonPage({
    required this.id,
    required this.name,
    this.photo,
    this.bio = '',
    this.department = '',
    this.place = '',
    this.born,
    this.died,
    this.acting = const [],
    this.crew = const [],
  });
  final int id;
  final String name, bio, department, place;
  final String? photo;
  final DateTime? born, died;
  final List<PersonCredit> acting; // parts played, newest first
  final List<PersonCredit> crew; // directing and writing credits, newest first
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
  Tmdb({String key = const String.fromEnvironment('TMDB_API_KEY'), http.Client? client, math.Random? random})
    : _key = key.trim(),
      _client = client ?? http.Client(),
      _rng = random ?? math.Random();

  /// The app-wide instance. Widgets listen to it and redraw when something arrives.
  /// Tests replace it with one backed by a fake client.
  static Tmdb instance = Tmdb();

  static const _api = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p';

  final String _key;
  final http.Client _client;
  final math.Random _rng;
  final Map<String, TmdbEpisode> _episodes = {};
  final Map<String, Future<List<Show>>> _lists = {};

  /// Next releases (episodes, seasons, films) for the titles passed to [syncUpcoming], soonest first.
  List<Release> upcoming = const [];

  /// True while [syncUpcoming] is fetching.
  bool upcomingLoading = false;
  String _upcomingFor = '';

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
  /// Results are kept for the session. Throws [TmdbException] when TMDB cannot answer.
  Future<List<Show>> list(String path, {Map<String, String> params = const {}, bool? movie}) {
    if (!enabled) return Future.error(TmdbException('No TMDB API key. Run with --dart-define-from-file=tmdb.json to load the catalogue.'));
    final key = '$path?${(params.entries.map((e) => '${e.key}=${e.value}').toList()..sort()).join('&')}';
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

  /// Well-rated films from a random page of TMDB's catalogue, for the Home screen. Only titles
  /// with a poster are kept. [loadPicks] fills it; `again: true` draws a new set.
  List<Show> picks = const [];
  bool picksLoading = false;
  String? picksError;
  int _picksPage = 0;
  static const _pickPages = 25;

  Future<void> loadPicks({bool again = false}) async {
    if (!enabled || picksLoading) return;
    if (!again && (picks.isNotEmpty || picksError != null)) return;
    picksLoading = true;
    picksError = null;
    notifyListeners();
    try {
      var page = 1 + _rng.nextInt(_pickPages);
      if (page == _picksPage) page = page % _pickPages + 1;
      final all = await list(
        '/discover/movie',
        params: {'sort_by': 'vote_average.desc', 'vote_count.gte': '2000', 'include_adult': 'false', 'page': '$page'},
        movie: true,
      );
      _picksPage = page;
      picks = ([for (final s in all) if (s.poster != null) s]..shuffle(_rng)).take(12).toList();
    } on TmdbException catch (e) {
      picksError = e.message;
    }
    picksLoading = false;
    notifyListeners();
  }

  /// Films in cinemas and new series premiering in the next [catalogueDays] days, most popular
  /// first, whoever's shelf they are on. [loadCatalogue] fills it for the Calendar.
  List<Release> catalogue = const [];
  bool catalogueLoading = false;
  String? catalogueError;
  bool _catalogueDone = false;
  static const catalogueDays = 130;

  Future<void> loadCatalogue({bool retry = false}) async {
    if (!enabled || catalogueLoading) return;
    if (!retry && (_catalogueDone || catalogueError != null)) return;
    catalogueLoading = true;
    catalogueError = null;
    notifyListeners();
    final from = today, to = today.add(const Duration(days: catalogueDays));
    final found = <String, Release>{};
    var asked = 0, failed = 0;

    Future<void> pull(bool movie, int page) async {
      asked++;
      try {
        final j = await _get(movie ? '/discover/movie' : '/discover/tv', {
          'sort_by': 'popularity.desc',
          'include_adult': 'false',
          'page': '$page',
          if (movie) ...{'primary_release_date.gte': isoDate(from), 'primary_release_date.lte': isoDate(to)} else ...{'first_air_date.gte': isoDate(from), 'first_air_date.lte': isoDate(to)},
        });
        if (j == null) {
          failed++;
          return;
        }
        for (final r in ((j['results'] as List?) ?? const []).whereType<Map>()) {
          if (r['id'] is! num) continue;
          final d = DateTime.tryParse('${r[movie ? 'release_date' : 'first_air_date'] ?? ''}');
          if (d == null) continue;
          final day = DateTime(d.year, d.month, d.day);
          if (day.isBefore(from) || day.isAfter(to)) continue;
          final show = _remember(_summary(r, isMovie: movie));
          if (show.poster == null) continue;
          found[show.id] = Release(day, show.id, movie ? 'Release day' : 'Series premiere', movie ? RelType.movie : RelType.series);
        }
      } catch (e) {
        failed++;
        debugPrint('TMDB: upcoming ${movie ? 'films' : 'series'} page $page failed: $e');
      }
    }

    await Future.wait([
      for (final movie in const [true, false])
        for (var page = 1; page <= 3; page++) pull(movie, page),
    ]);
    if (failed == asked) {
      catalogueError = lastProblem ?? 'TMDB could not answer. Check your connection.';
    } else {
      _catalogueDone = true;
      catalogue = found.values.toList()..sort((a, b) => a.d.compareTo(b.d));
    }
    catalogueLoading = false;
    notifyListeners();
  }

  final Map<String, String?> _imdbIds = {};

  /// The IMDb id of [show] such as `tt1375666`, or null when TMDB does not know it or cannot be reached.
  Future<String?> imdbId(Show show) async {
    if (!enabled || !show.isRemote) return null;
    if (_imdbIds.containsKey(show.id)) return _imdbIds[show.id];
    final j = await _get('/${show.isMovie ? 'movie' : 'tv'}/${show.id.substring(1)}/external_ids');
    if (j == null) return null; // not remembered, so the next visit asks again
    final id = j['imdb_id'];
    return _imdbIds[show.id] = id is String && id.startsWith('tt') ? id : null;
  }

  final Map<String, List<TmdbReview>> _reviews = {};

  /// User reviews of [show] from TMDB, newest first, kept for the session. Empty when there are
  /// none. Throws [TmdbException] when TMDB cannot answer.
  Future<List<TmdbReview>> reviews(Show show) async {
    if (!enabled) throw TmdbException('No TMDB API key. Run with --dart-define-from-file=tmdb.json to load reviews.');
    if (!show.isRemote) return const [];
    final cached = _reviews[show.id];
    if (cached != null) return cached;
    final j = await _get('/${show.isMovie ? 'movie' : 'tv'}/${show.id.substring(1)}/reviews');
    if (j == null) throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your connection.');
    final out = <TmdbReview>[];
    for (final r in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      final text = TmdbReview.tidy('${r['content'] ?? ''}');
      if (text.isEmpty) continue;
      final details = r['author_details'];
      final rating = details is Map && details['rating'] is num ? (details['rating'] as num).toDouble() : null;
      final author = '${r['author'] ?? ''}'.trim();
      out.add(TmdbReview(
        author: author.isEmpty ? 'A TMDB user' : author,
        content: text,
        rating: rating,
        date: DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal(),
        url: r['url'] is String ? r['url'] as String : null,
      ));
    }
    out.sort((a, b) => (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)));
    return _reviews[show.id] = out;
  }

  /// Trailers are often only in the film's own language, so ask for the common ones and prefer English.
  static const _videoLanguages = 'en,hi,ta,te,ml,kn,bn,mr,pa,ko,ja,zh,fr,es,de,it,pt,ru,tr,ar,null';

  final Map<String, Trailer?> _trailers = {};

  /// The best trailer for [show] on YouTube: an official trailer first, then any trailer, then a teaser,
  /// newest first within each. Null when there is none, or when TMDB cannot answer (that is not
  /// remembered, so the next visit asks again).
  Future<Trailer?> trailer(Show show) async {
    if (!enabled || !show.isRemote) return null;
    if (_trailers.containsKey(show.id)) return _trailers[show.id];
    final j = await _get('/${show.isMovie ? 'movie' : 'tv'}/${show.id.substring(1)}/videos', const {'language': 'en-US', 'include_video_language': _videoLanguages});
    if (j == null) return null;
    final ok = RegExp(r'^[A-Za-z0-9_-]{6,20}$');
    final found = <(int, int, DateTime, Trailer)>[];
    for (final v in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      final key = '${v['key'] ?? ''}';
      if ('${v['site']}' != 'YouTube' || !ok.hasMatch(key)) continue;
      final type = '${v['type']}';
      if (type != 'Trailer' && type != 'Teaser') continue;
      final official = v['official'] == true;
      final rank = (type == 'Trailer' ? 0 : 2) + (official ? 0 : 1);
      final name = '${v['name'] ?? ''}'.trim();
      final lang = '${v['iso_639_1'] ?? 'en'}';
      found.add((rank, lang == 'en' ? 0 : 1, DateTime.tryParse('${v['published_at'] ?? ''}') ?? DateTime(1970), Trailer(key: key, name: name.isEmpty ? 'Trailer' : name, teaser: type == 'Teaser')));
    }
    found.sort((a, b) {
      if (a.$1 != b.$1) return a.$1.compareTo(b.$1);
      if (a.$2 != b.$2) return a.$2.compareTo(b.$2);
      return b.$3.compareTo(a.$3);
    });
    return _trailers[show.id] = found.isEmpty ? null : found.first.$4;
  }

  final Map<String, Map<String, dynamic>> _providers = {};

  /// Where [show] can be watched in [region] (a two-letter country code), kept for the session.
  /// Empty lists when TMDB has nothing for that country. Throws [TmdbException] when TMDB cannot answer.
  Future<WatchProviders> providers(Show show, String region) async {
    if (!enabled) throw TmdbException('No TMDB API key. Run with --dart-define-from-file=tmdb.json to see where to watch.');
    final code = region.toUpperCase();
    if (!show.isRemote) return WatchProviders(region: code);
    var all = _providers[show.id];
    if (all == null) {
      final j = await _get('/${show.isMovie ? 'movie' : 'tv'}/${show.id.substring(1)}/watch/providers');
      if (j == null) throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your connection.');
      final r = j['results'];
      all = _providers[show.id] = r is Map<String, dynamic> ? r : <String, dynamic>{};
    }
    final here = all[code];
    if (here is! Map) return WatchProviders(region: code);
    List<WatchProvider> pick(List<String> keys) {
      final seen = <int>{};
      final out = <WatchProvider>[];
      for (final k in keys) {
        for (final p in (here[k] as List? ?? const []).whereType<Map>()) {
          final name = '${p['provider_name'] ?? ''}'.trim();
          final id = (p['provider_id'] as num?)?.toInt() ?? name.hashCode;
          if (name.isEmpty || !seen.add(id)) continue;
          final logo = p['logo_path'];
          out.add(WatchProvider(name: name, logo: logo is String && logo.isNotEmpty ? '$_img/w92$logo' : null));
        }
      }
      return out;
    }

    return WatchProviders(region: code, stream: pick(['flatrate']), free: pick(['free', 'ads']), rent: pick(['rent']), buy: pick(['buy']));
  }

  // ---- suggestions for where the person lives ----
  //
  // TMDB knows countries, languages and streaming services. It has no cities, cinemas or showtimes, so
  // "in cinemas" means TMDB's now-playing list for the country, not what a nearby cinema is showing.
  // Each call keeps its answers for the session (through [list], keyed by country), returns an empty
  // list when TMDB cannot answer, and leaves the reason in [suggestionError] under the row's key.

  final Map<String, String> _suggestionErrors = {};

  /// Why the row with [key] came back empty, or null when it did not fail. Keys are `cinemas:IN`,
  /// `streaming:IN` and `local:IN:Kerala`, as built by [suggestionKey].
  String? suggestionError(String key) => _suggestionErrors[key];

  static String suggestionKey(String row, String country, [String? admin]) => [row, country.toUpperCase(), if (admin != null && admin.isNotEmpty) admin].join(':');

  Future<List<Show>> _suggest(String key, Future<List<Show>> Function() load) async {
    if (!enabled) return const [];
    try {
      final out = await load();
      _suggestionErrors.remove(key);
      return out;
    } on TmdbException catch (e) {
      _suggestionErrors[key] = e.message;
      return const [];
    } catch (e) {
      debugPrint('TMDB: suggestions $key failed: $e');
      _suggestionErrors[key] = 'TMDB could not answer. Check your connection.';
      return const [];
    }
  }

  /// Takes titles from each list in turn, so no list crowds out the others, skipping repeats and
  /// titles without a poster.
  static List<Show> _interleave(List<List<Show>> lists, {int limit = 12}) {
    final seen = <String>{};
    final out = <Show>[];
    for (var i = 0; out.length < limit; i++) {
      var any = false;
      for (final l in lists) {
        if (i >= l.length) continue;
        any = true;
        final s = l[i];
        if (s.poster != null && seen.add(s.id) && out.length < limit) out.add(s);
      }
      if (!any) break;
    }
    return out;
  }

  /// TMDB's now-playing films for [country] (`/movie/now_playing` with `region`).
  Future<List<Show>> nowInCinemas(String country) => _suggest(
    suggestionKey('cinemas', country),
    () async => _interleave([await list('/movie/now_playing', params: {'region': country.toUpperCase(), 'page': '1'}, movie: true)]),
  );

  /// The most popular films and series on subscription services in [country]
  /// (`/discover/movie` and `/discover/tv` with `watch_region` and `with_watch_monetization_types=flatrate`).
  Future<List<Show>> popularOnStreaming(String country) => _suggest(suggestionKey('streaming', country), () async {
    final params = {
      'watch_region': country.toUpperCase(),
      'with_watch_monetization_types': 'flatrate',
      'sort_by': 'popularity.desc',
      'include_adult': 'false',
      'page': '1',
    };
    final lists = await Future.wait([
      list('/discover/movie', params: params, movie: true),
      list('/discover/tv', params: params, movie: false),
    ]);
    return _interleave(lists);
  });

  /// Popular films in the languages people in [country] (and, from GPS, [admin]) mostly watch, see
  /// [languagesFor]. Films only, one request per language, since TMDB's `with_original_language`
  /// takes a single language. Empty for countries with no language row.
  Future<List<Show>> localPicks(String country, [String? admin]) => _suggest(suggestionKey('local', country, admin), () async {
    final languages = languagesFor(country, admin);
    final lists = await Future.wait([
      for (final lang in languages)
        list(
          '/discover/movie',
          params: {'with_original_language': lang, 'sort_by': 'popularity.desc', 'vote_count.gte': '50', 'include_adult': 'false', 'page': '1'},
          movie: true,
        ),
    ]);
    return _interleave(lists);
  });

  /// Titles TMDB recommends alongside [show].
  Future<List<Show>> similar(Show show) =>
      list('/${show.isMovie ? 'movie' : 'tv'}/${show.id.substring(1)}/recommendations', movie: show.isMovie);

  /// Fetches the next release of every title in [shows]: the next episode of a series and the
  /// release date of a film that is not out yet. Does nothing when the set of titles is unchanged.
  Future<void> syncUpcoming(Iterable<Show> shows) async {
    final list = shows.where((s) => s.isRemote).toList();
    final key = (list.map((s) => s.id).toList()..sort()).join(',');
    if (!enabled || key == _upcomingFor) return;
    _upcomingFor = key;
    upcomingLoading = true;
    notifyListeners();
    final found = <Release>[];
    await Future.wait(list.map((s) async {
      try {
        final r = await _nextRelease(s);
        if (r != null) found.add(r);
      } catch (e) {
        debugPrint('TMDB: no release date for ${s.title}: $e');
      }
    }));
    if (key != _upcomingFor) return; // the library changed while this ran
    upcoming = found..sort((a, b) => a.d.compareTo(b.d));
    upcomingLoading = false;
    notifyListeners();
  }

  Future<Release?> _nextRelease(Show s) async {
    final j = await _get('/${s.isMovie ? 'movie' : 'tv'}/${s.id.substring(1)}');
    if (j == null) return null;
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
    final movies = <Show>[], series = <Show>[], people = <String>[], found = <Person>[];
    for (final r in ((j['results'] as List?) ?? const []).whereType<Map>()) {
      switch (r['media_type']) {
        case 'movie':
          movies.add(_remember(_summary(r, isMovie: true)));
        case 'tv':
          series.add(_remember(_summary(r, isMovie: false)));
        case 'person':
          final n = r['name'];
          if (n is String && people.length < 5) {
            people.add(n);
            found.add(Person(id: (r['id'] as num?)?.toInt(), name: n, role: '${r['known_for_department'] ?? ''}', photo: _photo(r['profile_path'])));
          }
      }
    }
    return SearchResults(movies, series, people, found);
  }

  static String? _photo(Object? path) => path is String && path.isNotEmpty ? '$_img/w185$path' : null;

  final Map<int, PersonPage> _people = {};

  /// Jobs that count as a creative credit on a person's page. Producers, crew and the like are left out.
  static const _keyJobs = {'Director', 'Creator', 'Writer', 'Screenplay', 'Story', 'Novel'};

  /// The page of [who]: biography and every film and series they acted in, directed or wrote, kept for the
  /// session. A person saved without an id is looked up by name first. Throws [TmdbException] when TMDB cannot answer.
  Future<PersonPage> person(Person who) async {
    if (!enabled) throw TmdbException('No TMDB API key. Run with --dart-define-from-file=tmdb.json to see cast and crew pages.');
    var id = who.id;
    if (id == null) {
      final f = await _get('/search/person', {'query': who.name, 'include_adult': 'false'});
      if (f == null) throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your connection.');
      final hit = ((f['results'] as List?) ?? const []).whereType<Map>().where((r) => r['id'] is num).firstOrNull;
      if (hit == null) throw TmdbException('TMDB has no page for ${who.name}.');
      id = (hit['id'] as num).toInt();
    }
    final cached = _people[id];
    if (cached != null) return cached;
    final j = await _get('/person/$id', {'append_to_response': 'combined_credits'});
    if (j == null) throw TmdbException(lastProblem ?? 'TMDB could not answer. Check your connection.');
    final cc = j['combined_credits'] is Map ? j['combined_credits'] as Map : const {};

    List<PersonCredit> credits(Object? raw, {required bool acting}) {
      final byId = <String, PersonCredit>{};
      for (final r in (raw is List ? raw : const []).whereType<Map>()) {
        final type = r['media_type'];
        if ((type != 'movie' && type != 'tv') || r['id'] is! num) continue;
        final genres = ((r['genre_ids'] as List?) ?? const []).whereType<num>();
        if (genres.contains(10767) || genres.contains(10763)) continue; // talk shows and news are not roles
        var role = '${acting ? r['character'] ?? '' : r['job'] ?? ''}'.trim();
        if (!acting && !_keyJobs.contains(role)) continue;
        final show = _remember(_summary(r, isMovie: type == 'movie'));
        final d = DateTime.tryParse('${r[type == 'movie' ? 'release_date' : 'first_air_date'] ?? ''}');
        final old = byId[show.id];
        if (old != null) {
          final have = old.role.split(', ');
          if (role.isEmpty || have.contains(role)) {
            role = old.role;
          } else if (old.role.isNotEmpty) {
            role = '${old.role}, $role';
          }
        }
        byId[show.id] = PersonCredit(show: show, role: role, date: d);
      }
      // Newest first. Titles with no date yet are announced but unreleased, so they lead.
      return byId.values.toList()..sort((a, b) => (b.date ?? DateTime(9999)).compareTo(a.date ?? DateTime(9999)));
    }

    return _people[id] = PersonPage(
      id: id,
      name: '${j['name'] ?? who.name}',
      photo: _photo(j['profile_path']) ?? who.photo,
      bio: TmdbReview.tidy('${j['biography'] ?? ''}'),
      department: '${j['known_for_department'] ?? ''}',
      place: '${j['place_of_birth'] ?? ''}'.trim(),
      born: DateTime.tryParse('${j['birthday'] ?? ''}'),
      died: DateTime.tryParse('${j['deathday'] ?? ''}'),
      acting: credits(cc['cast'], acting: true),
      crew: credits(cc['crew'], acting: false),
    );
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
    final castRaw = ((credits['cast'] as List?) ?? const []).whereType<Map>().where((c) => c['name'] is String).take(10).toList();
    final cast = [for (final c in castRaw.take(6)) c['name'] as String];
    final crew = ((credits['crew'] as List?) ?? const []).whereType<Map>();
    final Map? dirRaw = (isMovie ? crew.where((c) => c['job'] == 'Director') : ((j['created_by'] as List?) ?? const []).whereType<Map>()).where((c) => c['name'] is String).firstOrNull;
    final String? dir = dirRaw?['name'] as String?;
    final people = [
      for (final c in castRaw) Person(id: (c['id'] as num?)?.toInt(), name: c['name'] as String, role: '${c['character'] ?? ''}'.trim(), photo: _photo(c['profile_path'])),
      if (dirRaw != null) Person(id: (dirRaw['id'] as num?)?.toInt(), name: dirRaw['name'] as String, role: isMovie ? 'Director' : 'Creator', photo: _photo(dirRaw['profile_path'])),
    ];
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
        people: people,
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

  static List<String> _crewNamed(Object? crew, String job, {String? also}) => {
    for (final m in (crew as List?) ?? const [])
      if (m is Map && m['name'] is String && (m['job'] == job || m['job'] == also)) m['name'] as String,
  }.toList();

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
        airDate: DateTime.tryParse((raw['air_date'] as String?) ?? ''),
        rating: raw['vote_average'] is num && (raw['vote_count'] as num? ?? 0) > 0 ? (raw['vote_average'] as num).toDouble() : null,
        votes: (raw['vote_count'] as num?)?.toInt() ?? 0,
        directors: _crewNamed(raw['crew'], 'Director'),
        writers: _crewNamed(raw['crew'], 'Writer', also: 'Screenplay'),
        guests: [
          for (final g in (raw['guest_stars'] as List?) ?? const [])
            if (g is Map && g['name'] is String) g['name'] as String,
        ].take(12).toList(),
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
