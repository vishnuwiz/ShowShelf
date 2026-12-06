import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/jikan.dart';

Show anime(String title, {int year = 2013}) =>
    Show(id: 't9', kind: Kind.anime, title: title, pt: title, year: year, genre: '', r: 8, h: 0, v: 0, dir: '', syn: '');

void main() {
  test('titles match ignoring case and punctuation, then by year', () {
    final results = <Map>[
      {'mal_id': 1, 'title': 'Something Else', 'year': 2013},
      {'mal_id': 2, 'title': 'Shingeki no Kyojin', 'title_english': 'Attack on Titan', 'year': 2013},
    ];
    expect(Jikan.pickMatch(anime('attack on titan!'), results), 2);
    expect(Jikan.pickMatch(anime('Unknown Name', year: 2013), results), 1); // same year, first result
    expect(Jikan.pickMatch(anime('Unknown Name', year: 1999), results), isNull);
  });

  test('reviews skip spoilers and blanks, tidy the text and come newest first', () async {
    final log = <Uri>[];
    final j = Jikan(client: MockClient((req) async {
      log.add(req.url);
      if (req.url.path == '/v4/anime') {
        return http.Response(jsonEncode({'data': [{'mal_id': 16498, 'title': 'Shingeki no Kyojin', 'title_english': 'Attack on Titan', 'year': 2013}]}), 200);
      }
      return http.Response(jsonEncode({
        'data': [
          {'user': {'username': 'older'}, 'date': '2020-01-01T00:00:00+00:00', 'score': 7, 'review': 'Good.', 'is_spoiler': false},
          {'user': {'username': 'newer'}, 'date': '2022-05-05T00:00:00+00:00', 'score': 9, 'review': 'Great.\r\n\r\n\r\n\r\nReally.', 'is_spoiler': false},
          {'user': {'username': 'spoil'}, 'date': '2021-01-01T00:00:00+00:00', 'score': 5, 'review': 'He dies.', 'is_spoiler': true},
          {'user': {'username': 'blank'}, 'date': '2021-01-01T00:00:00+00:00', 'score': 5, 'review': '  ', 'is_spoiler': false},
        ],
      }), 200);
    }));
    final list = await j.reviews(anime('Attack on Titan'));
    expect(list.map((r) => r.author), ['newer', 'older']);
    expect(list.first.score, 9);
    expect(list.first.content, 'Great.\n\nReally.');
    expect(log.map((u) => u.path), ['/v4/anime', '/v4/anime/16498/reviews']);
    await j.reviews(anime('Attack on Titan'));
    expect(log, hasLength(2)); // kept for the session
  });

  test('no matching entry means no reviews, not an error', () async {
    final j = Jikan(client: MockClient((_) async => http.Response(jsonEncode({'data': []}), 200)));
    expect(await j.reviews(anime('Nothing Like This')), isEmpty);
  });

  test('a failing Jikan is retried, then reported', () async {
    var calls = 0;
    final j = Jikan(client: MockClient((_) async {
      calls++;
      return http.Response('busy', 503);
    }))..retryDelay = Duration.zero;
    await expectLater(j.reviews(anime('Anything')), throwsA(isA<JikanException>()));
    expect(calls, 3);
  });

  test('rate limiting is explained', () async {
    final j = Jikan(client: MockClient((_) async => http.Response('', 429)))..retryDelay = Duration.zero;
    await expectLater(
      j.reviews(anime('Anything')),
      throwsA(isA<JikanException>().having((e) => e.message, 'message', contains('rate limiting'))),
    );
  });
}
