import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/tmdb.dart';

void main() {
  test('without a key it makes no requests and keeps the painted poster', () async {
    var calls = 0;
    final t = Tmdb(
      key: '',
      client: MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    await t.loadAll();
    expect(calls, 0);
    expect(t.enabled, isFalse);
    expect(t.posterFor(byId('parasite')), isNull);
  });

  test('finds a poster by exact title, tv for series, and ignores look-alike results', () async {
    final seen = <Uri>[];
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        seen.add(req.url);
        final tv = req.url.path.endsWith('/search/tv');
        return http.Response(
          jsonEncode({
            'results': [
              {tv ? 'name' : 'title': 'Something Else', 'poster_path': '/wrong.jpg'},
              {tv ? 'name' : 'title': tv ? 'Severance' : 'Parasite', 'poster_path': tv ? '/sev.jpg' : '/par.jpg'},
            ],
          }),
          200,
        );
      }),
    );
    await t.loadAll([byId('parasite'), byId('severance')]);
    expect(t.posterFor(byId('parasite')), 'https://image.tmdb.org/t/p/w500/par.jpg');
    expect(t.posterFor(byId('severance')), 'https://image.tmdb.org/t/p/w500/sev.jpg');
    expect(seen.first.queryParameters['api_key'], 'abc123');
    expect(seen.first.queryParameters['primary_release_year'], '2019');
    expect(seen.any((u) => u.path.endsWith('/search/tv') && u.queryParameters['first_air_date_year'] == '2022'), isTrue);
  });

  test('a failing request leaves the painted poster', () async {
    final t = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('nope', 401)));
    await t.loadAll([byId('parasite')]);
    expect(t.posterFor(byId('parasite')), isNull);
  });

  test('a v4 token is sent as a bearer header, not in the URL', () async {
    late http.BaseRequest req;
    final t = Tmdb(
      key: 'aaa.bbb.ccc',
      client: MockClient((r) async {
        req = r;
        return http.Response('{"results":[]}', 200);
      }),
    );
    await t.load(byId('parasite'));
    expect(req.headers['Authorization'], 'Bearer aaa.bbb.ccc');
    expect(req.url.queryParameters.containsKey('api_key'), isFalse);
  });
}
