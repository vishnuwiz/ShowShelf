import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/tmdb.dart';

http.Response json(Object body) => http.Response(jsonEncode(body), 200);

Show summary(String id, {Kind kind = Kind.series, String title = 'Breaking Bad'}) =>
    Show(id: id, kind: kind, title: title, pt: title, year: 2008, genre: 'Drama', r: 8.9, h: 1, v: 1, dir: '', syn: '');

void main() {
  setUp(remoteShows.clear);
  tearDown(remoteShows.clear);

  test('without a key it makes no requests', () async {
    var calls = 0;
    final t = Tmdb(
      key: '',
      client: MockClient((_) async {
        calls++;
        return json({});
      }),
    );
    expect(t.enabled, isFalse);
    final s = summary('t1396');
    expect(await t.details(s), same(s));
    await t.refresh([s]);
    expect(calls, 0);
  });

  test('search returns real movies, series and people, and remembers them', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        expect(req.url.path, endsWith('/search/multi'));
        expect(req.url.queryParameters['api_key'], 'abc123');
        return json({
          'results': [
            {'media_type': 'movie', 'id': 550, 'title': 'Fight Club', 'release_date': '1999-10-15', 'genre_ids': [18], 'vote_average': 8.4, 'poster_path': '/fc.jpg', 'backdrop_path': '/fcb.jpg'},
            {'media_type': 'tv', 'id': 1396, 'name': 'Breaking Bad', 'first_air_date': '2008-01-20', 'genre_ids': [18, 80], 'poster_path': null},
            {'media_type': 'person', 'id': 287, 'name': 'Brad Pitt'},
          ],
        });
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
  });

  test('a search that fails throws instead of showing nothing', () async {
    final t = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('no', 401)));
    expect(() => t.search('x'), throwsA(isA<TmdbException>()));
  });

  test('a v4 token is sent as a bearer header, not in the URL', () async {
    late http.BaseRequest req;
    final t = Tmdb(
      key: 'aaa.bbb.ccc',
      client: MockClient((r) async {
        req = r;
        return json({'results': []});
      }),
    );
    await t.search('x');
    expect(req.headers['Authorization'], 'Bearer aaa.bbb.ccc');
    expect(req.url.queryParameters.containsKey('api_key'), isFalse);
  });

  test('discover loads trending, popular and top rated rows from TMDB', () async {
    final paths = <String>[];
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        paths.add(req.url.path);
        if (req.url.path.endsWith('/trending/all/week')) {
          return json({
            'results': [
              {'media_type': 'movie', 'id': 1, 'title': 'One'},
              {'media_type': 'tv', 'id': 2, 'name': 'Two'},
              {'media_type': 'person', 'id': 3, 'name': 'Nobody'},
            ],
          });
        }
        // popular and top-rated lists carry no media_type
        return json({
          'results': [
            {'id': 9, 'title': 'Nine', 'name': 'Nine'},
          ],
        });
      }),
    );
    final d = await t.discover();
    expect(d.trending.map((s) => s.id), ['m1', 't2']);
    expect(d.movies.single.id, 'm9');
    expect(d.series.single.id, 't9');
    expect(d.topRated.single.kind, Kind.movie);
    expect(paths, containsAll(['/3/movie/popular', '/3/tv/popular', '/3/movie/top_rated']));
  });

  test('discover throws when TMDB cannot answer', () async {
    final t = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('', 500)));
    expect(t.discover(), throwsA(isA<TmdbException>()));
  });

  test('details fill in cast, creator, seasons, runtime and the next episode date', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        if (req.url.path.endsWith('/tv/1396')) {
          return json({
            'overview': 'A teacher turns to crime.',
            'genres': [
              {'id': 18, 'name': 'Drama'},
            ],
            'created_by': [
              {'name': 'Vince Gilligan'},
            ],
            'episode_run_time': [47],
            'next_episode_to_air': {'air_date': '2999-01-02', 'season_number': 3, 'episode_number': 1},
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
          });
        }
        return json({'episodes': []});
      }),
    );
    remoteShows['t1396'] = summary('t1396');
    final full = await t.details(byId('t1396'));
    expect(full.seasons, [7, 13]);
    expect(full.dir, 'Vince Gilligan');
    expect(full.castNames, ['Bryan Cranston']);
    expect(full.epRun, 47);
    expect(full.nextDate, DateTime(2999, 1, 2));
    expect(full.nextLabel, 'Season 3 · Episode 1');
    expect(full.detailed, isTrue);
    expect(byId('t1396').detailed, isTrue);
  });

  test('a movie with a future release date is a release, and similar titles come along', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        return json({
          'release_date': '2999-05-01',
          'runtime': 101,
          'genres': [
            {'id': 878, 'name': 'Sci-Fi'},
          ],
          'credits': {
            'crew': [
              {'job': 'Director', 'name': 'A. Director'},
            ],
          },
          'similar': {
            'results': [
              {'id': 77, 'title': 'Like It', 'poster_path': '/l.jpg'},
            ],
          },
        });
      }),
    );
    remoteShows['m5'] = summary('m5', kind: Kind.movie, title: 'Far Future');
    final full = await t.details(byId('m5'));
    expect(full.run, 101);
    expect(full.dir, 'A. Director');
    expect(full.nextDate, DateTime(2999, 5, 1));
    expect(full.similar.single.id, 'm77');
    expect(releasesOf([full]).single.type, RelType.movie);
  });

  test('real episode names, stills and runtimes load for a series, with numbering as the fallback', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        final p = req.url.path;
        if (p.endsWith('/tv/42')) {
          return json({
            'seasons': [
              {'season_number': 1, 'episode_count': 2},
            ],
          });
        }
        if (p.endsWith('/tv/42/season/1')) {
          return json({
            'episodes': [
              {'episode_number': 1, 'name': 'Pilot', 'overview': 'It begins.', 'runtime': 56, 'still_path': '/s1.jpg'},
              {'episode_number': 2, 'name': '', 'overview': '', 'runtime': null, 'still_path': null},
            ],
          });
        }
        return json({});
      }),
    );
    remoteShows['t42'] = summary('t42', title: 'Example');
    final show = await t.details(byId('t42'));
    await Future<void>.delayed(const Duration(milliseconds: 50)); // episodes load in the background
    expect(t.titleOf(show, 1, 1), 'Pilot');
    expect(t.episode(show, 1, 1)!.still, 'https://image.tmdb.org/t/p/w300/s1.jpg');
    expect(t.minutesOf(show, 1, 1), 56);
    expect(t.titleOf(show, 1, 2), 'Episode 2');
    expect(t.minutesOf(show, 1, 2), isNull); // unknown stays unknown, never estimated
  });

  test('releasesOf lists only titles that have a date, oldest first', () {
    final a = Show(id: 't1', kind: Kind.series, title: 'A', pt: 'A', year: 2024, genre: '', r: 0, h: 0, v: 0, dir: '', syn: '', nextDate: DateTime(2030, 3, 2), nextLabel: 'Season 2 · Episode 1');
    final b = Show(id: 't2', kind: Kind.series, title: 'B', pt: 'B', year: 2024, genre: '', r: 0, h: 0, v: 0, dir: '', syn: '', nextDate: DateTime(2030, 1, 5), nextLabel: 'Season 1 · Episode 4');
    final c = summary('t3');
    final r = releasesOf([a, b, c]);
    expect(r.map((x) => x.id), ['t2', 't1']);
    expect(r.last.type, RelType.season);
    expect(r.first.type, RelType.ep);
  });
}
