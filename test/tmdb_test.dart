import 'dart:convert';
import 'dart:math';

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

  test('episode details carry air date, rating, crew and guest stars', () async {
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((req) async {
        if (!req.url.path.endsWith('/tv/42/season/1')) return http.Response('{"episodes":[]}', 200);
        return http.Response(
          jsonEncode({
            'episodes': [
              {
                'episode_number': 1,
                'name': 'Opening',
                'air_date': '2022-05-01',
                'vote_average': 7.8,
                'vote_count': 3,
                'crew': [
                  {'name': 'Ann', 'job': 'Director'},
                  {'name': 'Bob', 'job': 'Writer'},
                  {'name': 'Bob', 'job': 'Screenplay'},
                  {'name': 'Cat', 'job': 'Editor'},
                ],
                'guest_stars': [
                  {'name': 'Dan'},
                  {'name': 'Eve'},
                ],
              },
              {'episode_number': 2, 'name': 'Quiet', 'air_date': '', 'vote_average': 0, 'vote_count': 0},
            ],
          }),
          200,
        );
      }),
    );
    const show = Show(id: 't42', kind: Kind.series, title: 'Show', pt: 'Show', year: 2022, genre: '', r: 0, h: 0, v: 0, dir: '', syn: '', seasons: [2], detailed: true);
    await t.loadEpisodes(show);

    final e = t.episode(show, 1, 1)!;
    expect(e.airDate, DateTime(2022, 5, 1));
    expect(e.rating, 7.8);
    expect(e.directors, ['Ann']);
    expect(e.writers, ['Bob']); // Writer and Screenplay for the same person count once
    expect(e.guests, ['Dan', 'Eve']);
    final q = t.episode(show, 1, 2)!;
    expect(q.airDate, isNull);
    expect(q.rating, isNull); // nobody voted: no rating, not 0.0
    expect(q.guests, isEmpty);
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

  test('details keep each cast member\'s id, part and photo, and the director', () async {
    remoteShows['m100'] = const Show(id: 'm100', kind: Kind.movie, title: 'Alpha Movie', pt: 'Alpha Movie', year: 2020, genre: '', r: 8, h: 0, v: 0, dir: '', syn: '');
    final full = await fakeTmdb().details(byId('m100'));
    expect(full.people.map((p) => (p.id, p.name, p.role)), [(500, 'Ana Actor', 'The Hero'), (501, 'Dee Rector', 'Director')]);
    expect(full.castNames, ['Ana Actor']);
    final back = Show.fromJson(full.toJson());
    expect(back.people.map((p) => p.id), [500, 501]);
  });

  test('an older saved title with only names still lists its cast and crew', () {
    expect(alphaMovie.credited.map((p) => (p.id, p.name, p.role)), [(null, 'Ana Actor', 'Lead'), (null, 'Dee Rector', 'Director')]);
  });

  test('a person page lists acting and directing credits newest first, without talk shows or producer credits', () async {
    final page = await fakeTmdb().person(const Person(id: 500, name: 'Ana Actor'));
    expect(page.name, 'Ana Actor');
    expect(page.department, 'Acting');
    expect(page.born, DateTime(1985, 4, 2));
    expect(page.acting.map((c) => c.show.title), ['Beta Series', 'Alpha Movie', 'Gamma Movie']);
    expect(page.acting.map((c) => c.role), ['Mum', 'The Hero', '']);
    expect(page.crew.map((c) => c.show.title), ['Gamma Movie']);
    expect(page.crew.single.role, 'Director, Writer');
    expect(byId('m101').title, 'Gamma Movie'); // credits are remembered so they can open
  });

  test('a person saved without an id is found by name', () async {
    final page = await fakeTmdb().person(const Person(name: 'Ana Actor'));
    expect(page.id, 500);
  });

  test('a person page that cannot load throws', () async {
    final t = Tmdb(key: 'abc123', client: MockClient((_) async => http.Response('no', 500)));
    expect(() => t.person(const Person(id: 1, name: 'X')), throwsA(isA<TmdbException>()));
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

  test('random picks keep only titles with a poster, and ask again only when told to', () async {
    final log = <Uri>[];
    final t = fakeTmdb(log: log);
    await t.loadPicks();
    expect(t.picks.map((s) => s.title).toSet(), {'Zeta Pick', 'Eta Pick'}); // the one without a poster is dropped
    expect(t.picksLoading, isFalse);
    final asked = log.length;
    await t.loadPicks();
    expect(log.length, asked); // already have some
    await t.loadPicks(again: true);
    expect(log.length, greaterThan(asked));
    expect(log.every((u) => u.queryParameters['page'] != null && int.parse(u.queryParameters['page']!) >= 1), isTrue);
  });

  test('random picks come from a random page, and a second draw uses a different one', () async {
    final pages = <int>[];
    final t = Tmdb(
      key: 'abc123',
      random: Random(3),
      client: MockClient((req) async {
        pages.add(int.parse(req.url.queryParameters['page']!));
        return http.Response(jsonEncode({'results': [movieJson(1, 'One', poster: '/1.jpg')]}), 200);
      }),
    );
    await t.loadPicks();
    await t.loadPicks(again: true);
    expect(pages, hasLength(2));
    expect(pages.toSet(), hasLength(2));
    expect(pages.every((p) => p >= 1 && p <= 25), isTrue);
  });

  test('random picks that fail say why and are not retried in a loop', () async {
    var calls = 0;
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((_) async {
        calls++;
        return http.Response('nope', 401);
      }),
    );
    await t.loadPicks();
    expect(t.picks, isEmpty);
    expect(t.picksError, contains('rejected the API key'));
    await t.loadPicks();
    expect(calls, 1);
    await t.loadPicks(again: true);
    expect(calls, 2);
  });

  test('without a key random picks and the catalogue do nothing', () async {
    final t = Tmdb(key: '', client: MockClient((_) async => fail('no request expected')));
    await t.loadPicks();
    await t.loadCatalogue();
    expect(t.picks, isEmpty);
    expect(t.catalogue, isEmpty);
    expect(t.picksError, isNull);
    expect(t.catalogueError, isNull);
  });

  test('the catalogue lists films and premieres inside the window, soonest first', () async {
    final t = fakeTmdb(
      comingFilms: [
        movieJson(500, 'Late Film', date: isoDate(today.add(const Duration(days: 9))), poster: '/l.jpg'),
        movieJson(501, 'Early Film', date: isoDate(today.add(const Duration(days: 2))), poster: '/e.jpg'),
        movieJson(502, 'Old Film', date: isoDate(today.subtract(const Duration(days: 1))), poster: '/o.jpg'),
        movieJson(503, 'Far Film', date: isoDate(today.add(const Duration(days: Tmdb.catalogueDays + 5))), poster: '/f.jpg'),
        movieJson(504, 'Posterless Film', date: isoDate(today.add(const Duration(days: 3)))),
      ],
      comingSeries: [tvJson(600, 'New Show', date: isoDate(today.add(const Duration(days: 5))), poster: '/n.jpg')],
    );
    await t.loadCatalogue();
    expect(t.catalogue.map((r) => (r.id, r.type)), [('m501', RelType.movie), ('t600', RelType.series), ('m500', RelType.movie)]);
    expect(t.catalogue.first.d, today.add(const Duration(days: 2)));
    expect(t.catalogue[1].kindLabel, 'New series');
    expect(remoteShows.containsKey('m501'), isTrue); // the calendar can open it
    expect(t.catalogueLoading, isFalse);
    expect(t.catalogueError, isNull);
  });

  test('a catalogue that cannot load says why, and loads on retry', () async {
    var up = false;
    final t = Tmdb(
      key: 'abc123',
      client: MockClient((_) async {
        if (!up) return http.Response('nope', 503);
        return http.Response(jsonEncode({'results': [movieJson(700, 'Back Film', date: isoDate(today), poster: '/b.jpg')]}), 200);
      }),
    );
    await t.loadCatalogue();
    expect(t.catalogue, isEmpty);
    expect(t.catalogueError, contains('503'));
    await t.loadCatalogue(); // no retry loop without asking
    expect(t.catalogueError, isNotNull);
    up = true;
    await t.loadCatalogue(retry: true);
    expect(t.catalogueError, isNull);
    expect(t.catalogue.map((r) => r.id), ['m700']);
  });

  group('imdb id', () {
    test('comes from external_ids and is kept for the session', () async {
      final log = <Uri>[];
      final t = fakeTmdb(log: log);
      expect(await t.imdbId(alphaMovie), 'tt0100100');
      await t.imdbId(alphaMovie);
      expect(log, hasLength(1));
    });

    test('is null when TMDB has none, and for a title that is not from TMDB', () async {
      final t = fakeTmdb();
      expect(await t.imdbId(betaSeries), isNull);
      expect(await Tmdb(key: '').imdbId(alphaMovie), isNull);
    });
  });

  group('reviews', () {
    test('reviews are tidied, newest first, and blank ones are dropped', () async {
      final t = fakeTmdb();
      final list = await t.reviews(alphaMovie);
      expect(list.map((r) => r.author), ['Rae Reader', 'Older Owen']);
      expect(list.first.rating, 8.0);
      expect(list.first.content, startsWith('A wonderful film.\n\nWould watch again.'));
      expect(list.last.rating, isNull);
      expect(list.first.date!.year, 2024);
    });

    test('a title with no reviews gives an empty list, and a series uses the tv path', () async {
      final log = <Uri>[];
      final t = fakeTmdb(log: log);
      expect(await t.reviews(betaSeries), isEmpty);
      expect(log.single.path, '/3/tv/200/reviews');
    });

    test('reviews are cached for the session', () async {
      final log = <Uri>[];
      final t = fakeTmdb(log: log);
      await t.reviews(alphaMovie);
      await t.reviews(alphaMovie);
      expect(log, hasLength(1));
    });

    test('reviews throw when TMDB cannot be reached, and there is no key', () async {
      await expectLater(scriptedTmdb({}, down: () => true).reviews(alphaMovie), throwsA(isA<TmdbException>()));
      await expectLater(Tmdb(key: '').reviews(alphaMovie), throwsA(isA<TmdbException>()));
    });
  });

  group('watch providers', () {
    test('groups services by how to watch and drops repeats within a group', () async {
      final t = fakeTmdb();
      final us = await t.providers(alphaMovie, 'us');
      expect(us.region, 'US');
      expect(us.stream.map((p) => p.name), ['Netflix']);
      expect(us.rent.map((p) => p.name), ['Apple TV']);
      expect(us.buy.map((p) => p.name), ['Apple TV']);
      expect(us.free, isEmpty);
      expect(us.stream.single.logo, 'https://image.tmdb.org/t/p/w92/n.jpg');
    });

    test('uses the country asked for, and is empty where TMDB has nothing', () async {
      final t = fakeTmdb();
      expect((await t.providers(alphaMovie, 'IN')).stream.map((p) => p.name), ['Hotstar']);
      expect((await t.providers(alphaMovie, 'JP')).isEmpty, isTrue);
      expect((await t.providers(betaSeries, 'US')).isEmpty, isTrue);
    });

    test('asks once per title, whatever the country, and a series uses the tv path', () async {
      final log = <Uri>[];
      final t = fakeTmdb(log: log);
      await t.providers(alphaMovie, 'US');
      await t.providers(alphaMovie, 'IN');
      await t.providers(betaSeries, 'US');
      expect(log.map((u) => u.path), ['/3/movie/100/watch/providers', '/3/tv/200/watch/providers']);
    });

    test('throws when TMDB cannot be reached, and there is no key', () async {
      await expectLater(scriptedTmdb({}, down: () => true).providers(alphaMovie, 'US'), throwsA(isA<TmdbException>()));
      await expectLater(Tmdb(key: '').providers(alphaMovie, 'US'), throwsA(isA<TmdbException>()));
    });
  });
}
