import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'data.dart';

/// One anime review from MyAnimeList, as Jikan returns it.
class AnimeReview {
  const AnimeReview({required this.author, required this.content, this.score, this.date});
  final String author, content;
  final int? score; // out of 10
  final DateTime? date;
}

class JikanException implements Exception {
  JikanException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Anime reviews from MyAnimeList through Jikan (https://jikan.moe), a free unofficial API that
/// needs no key and allows about 3 requests a second. Reviews that are marked as spoilers are left out.
class Jikan {
  Jikan({http.Client? client}) : _client = client ?? http.Client();

  static Jikan instance = Jikan();

  final http.Client _client;
  final Map<String, List<AnimeReview>> _cache = {};
  Duration retryDelay = const Duration(milliseconds: 800);

  /// Lowercase letters and digits only, so "Attack on Titan: Final" and "attack on titan final" match.
  static String norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  /// The MyAnimeList entry in [results] (Jikan's anime search) that is [show], or null.
  /// An exact title match wins; otherwise the first result from the same year.
  static int? pickMatch(Show show, List<Map> results) {
    final want = norm(show.title);
    int? id(Map r) => (r['mal_id'] as num?)?.toInt();
    for (final r in results) {
      final names = [r['title'], r['title_english'], r['title_japanese'], for (final t in ((r['titles'] as List?) ?? const []).whereType<Map>()) t['title']];
      if (names.whereType<String>().any((n) => norm(n) == want)) return id(r);
    }
    if (show.year > 0) {
      for (final r in results) {
        final y = (r['year'] as num?)?.toInt() ?? int.tryParse('${r['aired']?['prop']?['from']?['year'] ?? ''}');
        if (y == show.year) return id(r);
      }
    }
    return null;
  }

  /// Reviews of [show] on MyAnimeList, newest first. Empty when MyAnimeList has no matching entry
  /// or no reviews. Throws [JikanException] when Jikan cannot answer.
  Future<List<AnimeReview>> reviews(Show show) async {
    final cached = _cache[show.id];
    if (cached != null) return cached;
    final search = await _get('/anime', {'q': show.title, 'limit': '8', 'sfw': 'true'});
    final results = ((search['data'] as List?) ?? const []).whereType<Map>().toList();
    final mal = pickMatch(show, results);
    if (mal == null) return _cache[show.id] = const [];
    final j = await _get('/anime/$mal/reviews');
    final out = <AnimeReview>[];
    for (final r in ((j['data'] as List?) ?? const []).whereType<Map>()) {
      if (r['is_spoiler'] == true) continue;
      final text = '${r['review'] ?? ''}'.replaceAll('\r\n', '\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
      if (text.isEmpty) continue;
      final user = r['user'];
      out.add(AnimeReview(
        author: user is Map && '${user['username'] ?? ''}'.isNotEmpty ? '${user['username']}' : 'A MyAnimeList user',
        content: text,
        score: (r['score'] as num?)?.toInt(),
        date: DateTime.tryParse('${r['date'] ?? ''}')?.toLocal(),
      ));
    }
    out.sort((a, b) => (b.date ?? DateTime(1970)).compareTo(a.date ?? DateTime(1970)));
    return _cache[show.id] = out;
  }

  Future<Map<String, dynamic>> _get(String path, [Map<String, String>? q]) async {
    var why = 'Jikan could not answer. Check your connection.';
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        final res = await _client.get(Uri.https('api.jikan.moe', '/v4$path', q)).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body);
          if (body is Map<String, dynamic>) return body;
        }
        why = res.statusCode == 429 ? 'MyAnimeList is rate limiting this app. Try again in a moment.' : 'Jikan answered with error ${res.statusCode}.';
        if (res.statusCode != 429 && res.statusCode < 500) break;
      } catch (e) {
        debugPrint('Jikan: $path failed (attempt $attempt): $e');
      }
      if (attempt < 3) await Future<void>.delayed(retryDelay * attempt);
    }
    throw JikanException(why);
  }
}
