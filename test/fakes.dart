import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/auth_service.dart';
import 'package:showshelf/cloud_store.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/tmdb.dart';

class FakeAuth implements AuthService {
  FakeAuth([this._user]);

  AppUser? _user;
  final _changes = StreamController<AppUser?>.broadcast();
  final calls = <String>[];
  AuthFailure? failNext;

  void _set(AppUser? u) {
    _user = u;
    _changes.add(u);
  }

  void _maybeFail() {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  @override
  AppUser? get current => _user;

  @override
  Stream<AppUser?> changes() => _changes.stream;

  @override
  Future<void> signIn(String email, String password) async {
    calls.add('signIn $email');
    _maybeFail();
    _set(AppUser(uid: 'u1', email: email));
  }

  @override
  Future<void> register(String email, String password) async {
    calls.add('register $email');
    _maybeFail();
    _set(AppUser(uid: _user?.isGuest == true ? _user!.uid : 'u2', email: email));
  }

  @override
  Future<void> sendReset(String email) async => calls.add('reset $email');

  @override
  Future<void> signInWithGoogle() async {
    calls.add('google');
    _maybeFail();
    _set(AppUser(uid: _user?.isGuest == true ? _user!.uid : 'u3', email: 'maya@gmail.com'));
  }

  @override
  Future<void> continueAsGuest() async {
    calls.add('guest');
    _set(const AppUser(uid: 'g1', isGuest: true));
  }

  @override
  Future<void> signOut() async {
    calls.add('signOut');
    _set(null);
  }
}

class NullCloud implements CloudStore {
  @override
  Future<Map<String, dynamic>?> load() async => null;

  @override
  Future<void> save(Map<String, dynamic> data) async {}
}

/// Profiles kept in memory. Usernames in [taken] belong to someone else.
class FakeProfiles implements ProfileStore {
  FakeProfiles({this.saved, this.taken = const {}, this.failLoad = false});

  /// A store that already holds a profile, for tests that are not about creating one.
  FakeProfiles.ready() : this(saved: const Profile(username: 'tester', displayName: 'Tess', avatar: 2));

  Profile? saved;
  final Set<String> taken;
  bool failLoad;
  final saves = <(Profile, String?)>[];

  @override
  Future<Profile?> load() async {
    if (failLoad) throw Exception('offline');
    return saved;
  }

  @override
  Future<void> save(Profile profile, {String? previous}) async {
    if (taken.contains(profile.username)) throw const UsernameTaken();
    saves.add((profile, previous));
    saved = profile;
  }
}

/// A library document that never arrives, to hold the app in its loading state.
class NeverCloud implements CloudStore {
  @override
  Future<Map<String, dynamic>?> load() => Future.any([]);

  @override
  Future<void> save(Map<String, dynamic> data) async {}
}

// ---- TMDB fixtures (test data only; the app ships none) ----

Map<String, dynamic> movieJson(int id, String title, {double r = 7.5, String date = '2020-01-01'}) => {
  'id': id,
  'title': title,
  'release_date': date,
  'vote_average': r,
  'genre_ids': [18],
  'overview': '$title overview.',
};

Map<String, dynamic> tvJson(int id, String name, {bool anime = false, double r = 8.0}) => {
  'id': id,
  'name': name,
  'first_air_date': '2021-05-01',
  'vote_average': r,
  'genre_ids': anime ? [16] : [18],
  'original_language': anime ? 'ja' : 'en',
  'overview': '$name overview.',
};

/// A TMDB client that answers from fixtures. [nextAir] is when series 200's next episode airs.
Tmdb fakeTmdb({DateTime? nextAir, List<Uri>? log}) {
  final air = isoDate(nextAir ?? today.add(const Duration(days: 2)));
  Map<String, dynamic> route(String path, Map<String, String> q) {
    switch (path) {
      case '/trending/all/week':
        return {
          'results': [
            {...movieJson(100, 'Alpha Movie', r: 8.1), 'media_type': 'movie'},
            {...tvJson(200, 'Beta Series'), 'media_type': 'tv'},
          ],
        };
      case '/trending/movie/week' || '/movie/popular' || '/movie/top_rated':
        return {
          'results': [movieJson(100, 'Alpha Movie', r: 8.1), movieJson(101, 'Gamma Movie', r: 7.2)],
        };
      case '/trending/tv/week' || '/tv/popular' || '/tv/top_rated':
        return {
          'results': [tvJson(200, 'Beta Series'), tvJson(201, 'Delta Series')],
        };
      case '/discover/tv':
        return {
          'results': [tvJson(300, 'Epsilon Anime', anime: true)],
        };
      case '/movie/100/recommendations':
        return {
          'results': [movieJson(101, 'Gamma Movie')],
        };
      case '/movie/100':
        return {...movieJson(100, 'Alpha Movie', r: 8.1), 'runtime': 125, 'genres': [{'id': 18, 'name': 'Drama'}], 'credits': {'cast': [{'name': 'Ana Actor'}], 'crew': [{'job': 'Director', 'name': 'Dee Rector'}]}};
      case '/movie/101':
        return {...movieJson(101, 'Gamma Movie'), 'runtime': 90, 'genres': [], 'credits': {'cast': [], 'crew': []}};
      case '/tv/200':
        return {
          ...tvJson(200, 'Beta Series'),
          'genres': [{'id': 18, 'name': 'Drama'}],
          'episode_run_time': [45],
          'seasons': [
            {'season_number': 1, 'episode_count': 3},
            {'season_number': 2, 'episode_count': 2},
          ],
          'next_episode_to_air': {'air_date': air, 'season_number': 2, 'episode_number': 2},
          'credits': {'cast': [{'name': 'Ana Actor'}, {'name': 'Bo Actor'}], 'crew': []},
          'created_by': [{'name': 'Cy Creator'}],
        };
      case '/tv/200/season/1':
        return {
          'episodes': [
            {'episode_number': 1, 'name': 'Pilot', 'runtime': 50},
            {'episode_number': 2, 'name': 'The Second', 'runtime': 44},
            {'episode_number': 3, 'name': 'Third Time', 'runtime': 46},
          ],
        };
      case '/tv/200/season/2':
        return {
          'episodes': [
            {'episode_number': 1, 'name': 'Return', 'runtime': 47},
            {'episode_number': 2, 'name': 'Finale', 'runtime': 52},
          ],
        };
      case '/search/multi':
        if ((q['query'] ?? '').toLowerCase().contains('alpha')) {
          return {
            'results': [
              {...movieJson(100, 'Alpha Movie'), 'media_type': 'movie'},
              {'media_type': 'person', 'name': 'Alpha Person'},
            ],
          };
        }
        return {'results': []};
    }
    return {'results': []};
  }

  return Tmdb(
    key: 'testkey',
    client: MockClient((req) async {
      log?.add(req.url);
      final path = req.url.path.replaceFirst('/3', '');
      return http.Response(jsonEncode(route(path, req.url.queryParameters)), 200);
    }),
  );
}

/// A TMDB client that answers each path from [routes] (an empty result list for any other path),
/// and fails the way a reset connection does while [down] returns true.
Tmdb scriptedTmdb(Map<String, Map<String, dynamic> Function(Map<String, String> q)> routes, {bool Function()? down}) {
  return Tmdb(
    key: 'testkey',
    client: MockClient((req) async {
      if (down?.call() ?? false) throw http.ClientException('Connection reset by peer');
      final path = req.url.path.replaceFirst('/3', '');
      final body = routes[path]?.call(req.url.queryParameters) ?? {'results': []};
      return http.Response(jsonEncode(body), 200);
    }),
  )..retryDelay = Duration.zero;
}

/// Titles as they are after TMDB details have loaded, the way a saved library restores them.
const alphaMovie = Show(
  id: 'm100',
  kind: Kind.movie,
  title: 'Alpha Movie',
  pt: 'Alpha Movie',
  year: 2020,
  genre: 'Drama',
  r: 8.1,
  h: 10,
  v: 0,
  castNames: ['Ana Actor'],
  dir: 'Dee Rector',
  syn: 'Alpha Movie overview.',
  run: 125,
  detailed: true,
);

const betaSeries = Show(
  id: 't200',
  kind: Kind.series,
  title: 'Beta Series',
  pt: 'Beta Series',
  year: 2021,
  genre: 'Drama',
  r: 8.0,
  h: 40,
  v: 1,
  castNames: ['Ana Actor', 'Bo Actor'],
  dir: 'Cy Creator',
  syn: 'Beta Series overview.',
  seasons: [3, 2],
  detailed: true,
  epRun: 45,
);

/// A saved library: Beta Series in progress (season 1 and the first episode of season 2 watched)
/// and Alpha Movie on the watchlist.
Map<String, dynamic> savedLibrary() => {
  'v': 1,
  'status': {'t200': 'watching', 'm100': 'plan'},
  'ratings': <String, int>{},
  'watched': {
    't200': ['1-1', '1-2', '1-3', '2-1'],
  },
  'reminders': <String>[],
  'recents': <String>[],
  'touched': {'t200': 2, 'm100': 1},
  'shows': {'t200': betaSeries.toJson(), 'm100': alphaMovie.toJson()},
};
