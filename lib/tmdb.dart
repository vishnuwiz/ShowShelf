import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'data.dart';

/// Real posters from TMDB (https://www.themoviedb.org).
///
/// Give the app a key at build time, and never commit it:
///
///     flutter run --dart-define=TMDB_API_KEY=your_key_here
///
/// Both the short v3 API key and the long v4 "Read Access Token" work. With no key
/// nothing is requested and the painted posters are used, so the app works offline.
///
/// This product uses the TMDB API but is not endorsed or certified by TMDB.
class Tmdb extends ChangeNotifier {
  Tmdb({String key = const String.fromEnvironment('TMDB_API_KEY'), http.Client? client}) : _key = key.trim(), _client = client ?? http.Client();

  /// The app-wide instance. Posters listen to it and redraw when a poster arrives.
  static final Tmdb instance = Tmdb();

  static const _api = 'https://api.themoviedb.org/3';
  static const _img = 'https://image.tmdb.org/t/p/w500';

  final String _key;
  final http.Client _client;
  final Map<String, String> _posters = {};
  final Set<String> _tried = {};
  bool _started = false;

  bool get enabled => _key.isNotEmpty;

  /// The poster URL for [show]: TMDB's if it has arrived, otherwise [Show.poster].
  String? posterFor(Show show) => _posters[show.id] ?? show.poster;

  /// Looks up every title once. Safe to call repeatedly; failures leave the painted poster.
  Future<void> loadAll([Iterable<Show> shows = titles]) async {
    if (!enabled || _started) return;
    _started = true;
    for (final show in shows) {
      await load(show);
    }
  }

  Future<void> load(Show show) async {
    if (!enabled || _posters.containsKey(show.id) || !_tried.add(show.id)) return;
    try {
      final path = await _findPoster(show);
      if (path != null) {
        _posters[show.id] = '$_img$path';
        notifyListeners();
      }
    } catch (e) {
      debugPrint('TMDB lookup failed for ${show.title}: $e');
    }
  }

  Future<String?> _findPoster(Show show) async {
    final tv = !show.isMovie;
    // Anime and series are TV on TMDB. Try the full title first, then the part before a colon.
    final names = {show.title, show.title.split(':').first.trim()};
    for (final name in names) {
      for (final withYear in [true, false]) {
        final q = <String, String>{
          'query': name,
          'include_adult': 'false',
          if (withYear) (tv ? 'first_air_date_year' : 'primary_release_year'): '${show.year}',
          if (_isV3) 'api_key': _key,
        };
        final res = await _client.get(Uri.parse('$_api/search/${tv ? 'tv' : 'movie'}').replace(queryParameters: q), headers: _headers);
        if (res.statusCode != 200) return null; // bad key or rate limit: stop trying
        final results = (jsonDecode(res.body)['results'] as List).cast<Map<String, dynamic>>();
        for (final r in results) {
          final poster = r['poster_path'] as String?;
          if (poster != null && _sameTitle(name, (r[tv ? 'name' : 'title'] ?? '') as String)) return poster;
        }
      }
    }
    return null;
  }

  // v3 keys are short hex strings sent as ?api_key=; v4 tokens are JWTs sent as a bearer header.
  bool get _isV3 => !_key.contains('.');
  Map<String, String> get _headers => _isV3 ? const {} : {'Authorization': 'Bearer $_key', 'accept': 'application/json'};

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Guards against a wrong poster: the result must have the same title as the search.
  static bool _sameTitle(String a, String b) => _norm(a) == _norm(b);
}
