import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// IMDb, Rotten Tomatoes and Metacritic scores for one title, from OMDb (https://www.omdbapi.com).
class Scores {
  const Scores({this.imdb, this.imdbVotes, this.rottenTomatoes, this.metacritic});

  final double? imdb; // out of 10
  final String? imdbVotes; // "2,713,293"
  final int? rottenTomatoes; // percent
  final int? metacritic; // out of 100

  bool get isEmpty => imdb == null && rottenTomatoes == null && metacritic == null;

  /// Reads an OMDb response. Null when OMDb found nothing for the title.
  static Scores? fromJson(Map<String, dynamic> j) {
    if (j['Response'] == 'False') return null;
    double? imdb;
    int? rt, meta;
    final r = double.tryParse('${j['imdbRating'] ?? ''}');
    if (r != null) imdb = r;
    for (final e in ((j['Ratings'] as List?) ?? const []).whereType<Map>()) {
      final v = '${e['Value'] ?? ''}';
      switch (e['Source']) {
        case 'Rotten Tomatoes':
          rt = int.tryParse(v.replaceAll('%', ''));
        case 'Metacritic':
          meta = int.tryParse(v.split('/').first);
      }
    }
    meta ??= int.tryParse('${j['Metascore'] ?? ''}');
    final votes = '${j['imdbVotes'] ?? ''}';
    final s = Scores(imdb: imdb, imdbVotes: votes.isEmpty || votes == 'N/A' ? null : votes, rottenTomatoes: rt, metacritic: meta);
    return s.isEmpty ? null : s;
  }
}

/// Looks up [Scores] by IMDb id. Give the app a free key at build time (never commit it):
///
///     flutter run --dart-define-from-file=tmdb.json     // with "OMDB_API_KEY" in that file
///
/// Without a key nothing is requested and the scores simply do not appear. A free key allows
/// 1,000 requests a day, so answers are kept for the session.
class Omdb {
  Omdb({String key = const String.fromEnvironment('OMDB_API_KEY'), http.Client? client}) : _key = key.trim(), _client = client ?? http.Client();

  static Omdb instance = Omdb();

  final String _key;
  final http.Client _client;
  final Map<String, Future<Scores?>> _cache = {};
  Duration retryDelay = const Duration(milliseconds: 500);

  bool get enabled => _key.isNotEmpty;

  /// The scores for [imdbId] such as `tt1375666`, or null when OMDb has none or cannot be reached.
  Future<Scores?> scores(String imdbId) {
    if (!enabled) return Future.value();
    return _cache[imdbId] ??= () async {
      final s = await _fetch(imdbId);
      if (s.failed) _cache.remove(imdbId); // try again next time
      return s.scores;
    }();
  }

  Future<({Scores? scores, bool failed})> _fetch(String imdbId) async {
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final res = await _client.get(Uri.https('www.omdbapi.com', '/', {'i': imdbId, 'apikey': _key})).timeout(const Duration(seconds: 12));
        if (res.statusCode == 401) {
          debugPrint('OMDb: the API key was rejected');
          return (scores: null, failed: false);
        }
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body);
          return (scores: body is Map<String, dynamic> ? Scores.fromJson(body) : null, failed: false);
        }
      } catch (e) {
        debugPrint('OMDb: $imdbId failed (attempt $attempt): $e');
      }
      if (attempt < 3) await Future<void>.delayed(retryDelay * attempt);
    }
    return (scores: null, failed: true);
  }
}
