import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/tmdb.dart';

import 'fakes.dart';

void main() {
  tearDown(remoteShows.clear);

  test('without a key it makes no requests and the catalogue reports why', () async {
    var calls = 0;
    final t = Tmdb(
      key: '',
      client: MockClient((_) async {
        calls++;
        return http.Response('{}', 200);
      }),
    );
    expect(t.enabled, isFalse);
    await expectLater(t.list('/movie/popular', movie: true), throwsA(isA<TmdbException>()));
    await t.syncUpcoming([betaSeries]);
    expect(calls, 0);
    expect(t.upcoming, isEmpty);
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
    await t.search('anything');
    expect(req.headers['Authorization'], 'Bearer aaa.bbb.ccc');
    expect(req.url.queryParameters.containsKey('api_key'), isFalse);
  });

  test('lists read mixed results, remember the titles and are fetched once', () async {
    final log = <Uri>[];
    final t = fakeTmdb(log: log);
    final a = await t.list('/trending/all/week');
    final b = await t.list('/trending/all/week');
    expect(a.map((s) => s.id), ['m100', 't200']);
    expect(a.first.isMovie, isTrue);
    expect(identical(a, b), isTrue);
    expect(log.where((u) => u.path.endsWith('/trending/all/week')), hasLength(1));
    expect(log.first.queryParameters['api_key'], 'testkey');
    expect(byId('t200').title, 'Beta Series');
  });

  test('anime is told apart from other series', () async {
    final list = await fakeTmdb().list('/discover/tv', params: {'with_genres': '16'}, movie: false);
    expect(list.single.kind, Kind.anime);
  });

  test('a failed list is not kept, so the next visit tries again', () async {
    var calls = 0;
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((_) async {
        calls++;
        return calls == 1 ? http.Response('down', 503) : http.Response(jsonEncode({'results': [movieJson(1, 'Later')]}), 200);
      }),
    );
    await expectLater(t.list('/movie/popular', movie: true), throwsA(isA<TmdbException>()));
    expect((await t.list('/movie/popular', movie: true)).single.title, 'Later');
  });

  test('episode names, runtimes and stills come from TMDB, with plain fallbacks', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        if (req.url.path.endsWith('/tv/42/season/1')) {
          return http.Response(
            jsonEncode({
              'episodes': [
                {'episode_number': 1, 'name': 'Opening', 'overview': 'It begins.', 'runtime': 56, 'still_path': '/s1.jpg'},
                {'episode_number': 2, 'name': 'Middle', 'overview': '', 'runtime': null, 'still_path': null},
              ],
            }),
            200,
          );
        }
        return http.Response('{"episodes":[]}', 200); // season 2: nothing yet
      }),
    );
    const show = Show(id: 't42', kind: Kind.series, title: 'Show', pt: 'Show', year: 2022, genre: '', r: 0, h: 0, v: 0, dir: '', syn: '', seasons: [2, 1], detailed: true);
    await t.loadEpisodes(show);

    expect(t.episode(show, 1, 1)!.still, 'https://image.tmdb.org/t/p/w300/s1.jpg');
    expect(t.episode(show, 1, 1)!.overview, 'It begins.');
    expect(t.titleOf(show, 1, 1), 'Opening');
    expect(t.minutesOf(show, 1, 1), 56);
    // No runtime anywhere: unknown, not estimated.
    expect(t.minutesOf(show, 1, 2), isNull);
    // Season 2 returned nothing: just the number.
    expect(t.titleOf(show, 2, 1), 'Episode 1');
  });

  test('an episode without its own runtime uses the series typical length', () {
    expect(Tmdb(key: '').minutesOf(betaSeries, 1, 1), 45);
  });

  test('upcoming lists the next episode of a series and films not out yet', () async {
    final t = fakeTmdb(nextAir: today.add(const Duration(days: 3)));
    await t.syncUpcoming([betaSeries, alphaMovie]); // Alpha Movie came out in 2020
    expect(t.upcoming, hasLength(1));
    final r = t.upcoming.single;
    expect(r.id, 't200');
    expect(r.label, 'Season 2 · Episode 2');
    expect(r.d, today.add(const Duration(days: 3)));
    expect(t.upcomingLoading, isFalse);
  });

  test('details read the typical episode length', () async {
    remoteShows['t200'] = const Show(id: 't200', kind: Kind.series, title: 'Beta Series', pt: 'Beta Series', year: 2021, genre: '', r: 8, h: 0, v: 0, dir: '', syn: '');
    final full = await fakeTmdb().details(byId('t200'));
    expect(full.epRun, 45);
    expect(full.seasons, [3, 2]);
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
    remoteShows['t1396'] = const Show(id: 't1396', kind: Kind.series, title: 'Breaking Bad', pt: 'Breaking Bad', year: 2008, genre: 'Drama', r: 8.9, h: 1, v: 1, dir: '', syn: '');
    final full = await t.details(byId('t1396'));
    expect(full.seasons, [7, 13]);
    expect(full.dir, 'Vince Gilligan');
    expect(full.castNames, ['Bryan Cranston']);
    expect(full.detailed, isTrue);
  });

  test('a search that fails throws instead of showing nothing', () async {
    final t = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('no', 401)));
    expect(() => t.search('x'), throwsA(isA<TmdbException>()));
  });

  test('a failed list says why: bad key, or TMDB unreachable', () async {
    final bad = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('nope', 401)));
    await expectLater(
      bad.list('/movie/popular', movie: true),
      throwsA(isA<TmdbException>().having((e) => e.message, 'message', contains('rejected the API key'))),
    );
    final offline = Tmdb(key: 'abc123', client: MockClient((_) async => throw http.ClientException('no route')))
      ..retryDelay = Duration.zero;
    await expectLater(
      offline.list('/movie/popular', movie: true),
      throwsA(isA<TmdbException>().having((e) => e.message, 'message', contains('Could not reach TMDB'))),
    );
  });

  test('a connection reset is retried and the request then succeeds', () async {
    var calls = 0;
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((_) async {
        calls++;
        if (calls < 3) throw http.ClientException('Connection reset by peer');
        return http.Response('{"results": []}', 200);
      }),
    )..retryDelay = Duration.zero;
    final list = await t.list('/movie/popular', movie: true);
    expect(list, isEmpty);
    expect(calls, 3);
  });

  group('catalogue upcoming and random picks', () {
    Map<String, dynamic> withPoster(Map<String, dynamic> j) => {...j, 'poster_path': '/p${j['id']}.jpg'};

    test('upcoming loads premieres in range and merges them with the shelf, without duplicates', () async {
      final soon = isoDate(today.add(const Duration(days: 1)));
      final t = scriptedTmdb({
        '/discover/movie': (_) => {
          'results': [
            withPoster(movieJson(500, 'Zeta Film', date: soon)),
            withPoster(movieJson(501, 'Long Ago', date: '2001-01-01')), // outside the window
            {'id': 502, 'title': 'No Date'},
          ],
        },
        '/discover/tv': (_) => {
          'results': [withPoster({...tvJson(600, 'Eta Series'), 'first_air_date': soon})],
        },
      });
      await t.loadCatalogueUpcoming();
      expect(t.catalogueFailed, isFalse);
      expect(t.catalogueUpcoming.map((r) => r.id).toSet(), {'m500', 't600'});
      expect(t.catalogueUpcoming, hasLength(2)); // three pages of the same title still count once
      expect(t.catalogueUpcoming.firstWhere((r) => r.id == 'm500').label, 'In cinemas');
      expect(remoteShows['m500']!.title, 'Zeta Film');
      expect(t.calendar.map((r) => r.id).where((id) => id == 'm500'), hasLength(1));
    });

    test('a failed upcoming load says so and can be retried', () async {
      var down = true;
      final t = scriptedTmdb({
        '/discover/movie': (_) => {
          'results': [withPoster(movieJson(500, 'Zeta Film', date: isoDate(today)))],
        },
      }, down: () => down);
      await t.loadCatalogueUpcoming();
      expect(t.catalogueFailed, isTrue);
      expect(t.catalogueUpcoming, isEmpty);
      down = false;
      await t.refreshCalendar();
      expect(t.catalogueFailed, isFalse);
      expect(t.catalogueUpcoming.map((r) => r.id), ['m500']);
    });

    test('random picks mix films and series, skip the shelf and titles without a poster', () async {
      final pages = <String>[];
      final t = scriptedTmdb({
        '/discover/movie': (q) {
          pages.add('movie ${q['page']}');
          return {
            'results': [withPoster(movieJson(1, 'One')), withPoster(movieJson(2, 'Two')), movieJson(3, 'No Poster')],
          };
        },
        '/discover/tv': (q) {
          pages.add('tv ${q['page']}');
          return {
            'results': [withPoster(tvJson(4, 'Four'))],
          };
        },
      });
      final picks = await t.randomPicks(exclude: {'m2'});
      expect(picks.map((p) => p.id).toSet(), {'m1', 't4'});
      expect(pages, hasLength(2));
      expect(pages.map((p) => int.parse(p.split(' ').last)), everyElement(inInclusiveRange(1, 25)));
    });

    test('random picks throw when TMDB cannot be reached', () async {
      final t = scriptedTmdb({}, down: () => true);
      await expectLater(t.randomPicks(), throwsA(isA<TmdbException>()));
    });
  });
}
