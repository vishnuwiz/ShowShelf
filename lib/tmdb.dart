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
  String? backdropFor(Show show) => _backdrops[show.id];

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
    for (final name in names) {
      for (final withYear in [true, false]) {
        final j = await _get('/search/${tv ? 'tv' : 'movie'}', {
          'query': name,
          'include_adult': 'false',
          if (withYear) (tv ? 'first_air_date_year' : 'primary_release_year'): '${show.year}',
        });
        if (j == null) return null; // bad key or rate limit: stop trying
        final results = ((j['results'] as List?) ?? const []).whereType<Map>();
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
    return null;
  }

  Future<Map<String, dynamic>?> _get(String path, [Map<String, String> params = const {}]) async {
    final q = {...params, if (_isV3) 'api_key': _key};
    final uri = Uri.parse('$_api$path').replace(queryParameters: q.isEmpty ? null : q);
    final res = await _client.get(uri, headers: _headers);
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
