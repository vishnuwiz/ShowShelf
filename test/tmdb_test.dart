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

  test('loads backdrops and real episode details for a series, and falls back for the rest', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        final p = req.url.path;
        if (p.endsWith('/search/tv')) {
          return http.Response(
            jsonEncode({
              'results': [
                {'id': 42, 'name': 'Severance', 'poster_path': '/p.jpg', 'backdrop_path': '/b.jpg'},
              ],
            }),
            200,
          );
        }
        if (p.endsWith('/tv/42/season/1')) {
          return http.Response(
            jsonEncode({
              'episodes': [
                {'episode_number': 1, 'name': 'Good News About Hell', 'overview': 'Mark starts a new job.', 'runtime': 56, 'still_path': '/s1.jpg'},
                {'episode_number': 2, 'name': 'Half Loop', 'overview': '', 'runtime': null, 'still_path': null},
              ],
            }),
            200,
          );
        }
        return http.Response('{"episodes":[]}', 200); // season 2: nothing yet
      }),
    );
    final show = byId('severance');
    await t.loadAll([show]);

    expect(t.backdropFor(show), 'https://image.tmdb.org/t/p/w780/b.jpg');
    expect(t.episode(show, 1, 1)!.still, 'https://image.tmdb.org/t/p/w300/s1.jpg');
    expect(t.episode(show, 1, 1)!.overview, 'Mark starts a new job.');
    expect(t.titleOf(show, 1, 1), 'Good News About Hell');
    expect(t.minutesOf(show, 1, 1), 56);
    // No runtime from TMDB: the built-in estimate is used instead.
    expect(t.minutesOf(show, 1, 2), epMin(show, 1, 2));
    // Season 2 returned nothing: the built-in name is used.
    expect(t.titleOf(show, 2, 1), epTitle(show, 2, 1));
  });

  test('movies never ask for episodes', () async {
    final paths = <String>[];
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        paths.add(req.url.path);
        return http.Response(
          jsonEncode({
            'results': [
              {'id': 7, 'title': 'Parasite', 'poster_path': '/par.jpg'},
            ],
          }),
          200,
        );
      }),
    );
    await t.loadAll([byId('parasite')]);
    expect(paths.any((p) => p.contains('/season/')), isFalse);
  });

  test('search returns real movies, series and people, and remembers them', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        expect(req.url.path, endsWith('/search/multi'));
        return http.Response(
          jsonEncode({
            'results': [
              {'media_type': 'movie', 'id': 550, 'title': 'Fight Club', 'release_date': '1999-10-15', 'genre_ids': [18], 'vote_average': 8.4, 'poster_path': '/fc.jpg', 'backdrop_path': '/fcb.jpg'},
              {'media_type': 'tv', 'id': 1396, 'name': 'Breaking Bad', 'first_air_date': '2008-01-20', 'genre_ids': [18, 80], 'poster_path': null},
              {'media_type': 'person', 'id': 287, 'name': 'Brad Pitt'},
            ],
          }),
          200,
        );
      }),
    );
    final r = await t.search('fight');
    expect(r.movies.single.title, 'Fight Club');
    expect(r.movies.single.year, 1999);
    expect(r.movies.single.poster, 'https://image.tmdb.org/t/p/w500/fc.jpg');
    expect(r.series.single.id, 't1396');
    expect(r.series.single.poster, isNull);
    expect(r.people, ['Brad Pitt']);
    expect(byId('m550').title, 'Fight Club');
    expect(t.posterFor(byId('m550')), isNotNull);
    remoteShows.clear();
  });

  test('details fill in cast, director and seasons for a searched series', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        if (req.url.path.endsWith('/tv/1396')) {
          return http.Response(
            jsonEncode({
              'overview': 'A teacher turns to crime.',
              'genres': [
                {'id': 18, 'name': 'Drama'},
              ],
              'created_by': [
                {'name': 'Vince Gilligan'},
              ],
              'seasons': [
                {'season_number': 0, 'episode_count': 5},
                {'season_number': 1, 'episode_count': 7},
                {'season_number': 2, 'episode_count': 13},
              ],
              'credits': {
                'cast': [
                  {'name': 'Bryan Cranston'},
                ],
              },
            }),
            200,
          );
        }
        return http.Response('{"episodes":[]}', 200);
      }),
    );
    remoteShows['t1396'] = const Show(id: 't1396', kind: Kind.series, title: 'Breaking Bad', pt: 'Breaking Bad', year: 2008, genre: 'Drama', r: 8.9, h: 1, v: 1, cast: [], dir: '', syn: '');
    final full = await t.details(byId('t1396'));
    expect(full.seasons, [7, 13]);
    expect(full.dir, 'Vince Gilligan');
    expect(full.castNames, ['Bryan Cranston']);
    expect(full.detailed, isTrue);
    remoteShows.clear();
  });

  test('a search that fails throws instead of showing nothing', () async {
    final t = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('no', 401)));
    expect(() => t.search('x'), throwsA(isA<TmdbException>()));
  });
}
