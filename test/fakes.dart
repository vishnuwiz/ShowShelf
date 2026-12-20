import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart' show addTearDown;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/auth_service.dart';
import 'package:showshelf/cloud_store.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/list_store.dart';
import 'package:showshelf/region.dart';
import 'package:showshelf/review_store.dart';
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

  @override
  Future<void> reauthenticate({String? password}) async {
    calls.add('reauth $password');
    _maybeFail();
  }

  @override
  Future<void> deleteAccount() async {
    calls.add('deleteAccount');
    _maybeFail();
    _set(null);
  }
}

class NullCloud implements CloudStore {
  @override
  Future<Map<String, dynamic>?> load() async => null;

  @override
  Future<void> save(Map<String, dynamic> data) async {}

  @override
  Future<void> delete() async {}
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

  bool deleted = false;

  @override
  Future<void> delete() async {
    deleted = true;
    saved = null;
  }
}

/// A library document that never arrives, to hold the app in its loading state.
class NeverCloud implements CloudStore {
  @override
  Future<Map<String, dynamic>?> load() => Future.any([]);

  @override
  Future<void> save(Map<String, dynamic> data) async {}

  @override
  Future<void> delete() async {}
}

// ---- TMDB fixtures (test data only; the app ships none) ----

Map<String, dynamic> movieJson(int id, String title, {double r = 7.5, String date = '2020-01-01', String? poster}) => {
  'id': id,
  'poster_path': ?poster,
  'title': title,
  'release_date': date,
  'vote_average': r,
  'genre_ids': [18],
  'overview': '$title overview.',
};

Map<String, dynamic> tvJson(int id, String name, {bool anime = false, double r = 8.0, String date = '2021-05-01', String? poster}) => {
  'id': id,
  'poster_path': ?poster,
  'name': name,
  'first_air_date': date,
  'vote_average': r,
  'genre_ids': anime ? [16] : [18],
  'original_language': anime ? 'ja' : 'en',
  'overview': '$name overview.',
};

/// A TMDB client that answers from fixtures. [nextAir] is when series 200's next episode airs.
/// [comingFilms] and [comingSeries] are what the catalogue lists as coming out, and [picksFail]
/// makes the random-picks request answer with an error.
///
/// The region rows are empty unless given: [cinemas] answers `/movie/now_playing`, [streamingFilms] and
/// [streamingSeries] answer the `watch_region` discover calls, [localFilms] answers discover by original
/// language, and [suggestionsFail] makes all of those answer with an error. [log] records every request.
Tmdb fakeTmdb({
  DateTime? nextAir,
  List<Uri>? log,
  List<Map<String, dynamic>> comingFilms = const [],
  List<Map<String, dynamic>> comingSeries = const [],
  bool picksFail = false,
  List<Map<String, dynamic>> cinemas = const [],
  List<Map<String, dynamic>> streamingFilms = const [],
  List<Map<String, dynamic>> streamingSeries = const [],
  List<Map<String, dynamic>> localFilms = const [],
  bool Function()? suggestionsFail,
}) {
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
      case '/movie/now_playing':
        return {'results': cinemas};
      case '/discover/tv':
        if (q.containsKey('watch_region')) return {'results': streamingSeries};
        if (q.containsKey('first_air_date.gte')) return {'results': q['page'] == '1' ? comingSeries : []};
        return {
          'results': [tvJson(300, 'Epsilon Anime', anime: true)],
        };
      case '/discover/movie':
        if (q.containsKey('watch_region')) return {'results': streamingFilms};
        if (q.containsKey('with_original_language')) return {'results': localFilms};
        if (q.containsKey('primary_release_date.gte')) return {'results': q['page'] == '1' ? comingFilms : []};
        return {
          'results': [
            movieJson(600, 'Zeta Pick', r: 8.6, poster: '/z.jpg'),
            movieJson(601, 'Eta Pick', r: 8.4, poster: '/e.jpg'),
            movieJson(602, 'Posterless Pick', r: 8.2),
          ],
        };
      case '/movie/100/recommendations':
        return {
          'results': [movieJson(101, 'Gamma Movie')],
        };
      case '/movie/100':
        return {...movieJson(100, 'Alpha Movie', r: 8.1), 'runtime': 125, 'genres': [{'id': 18, 'name': 'Drama'}], 'credits': {'cast': [{'id': 500, 'name': 'Ana Actor', 'character': 'The Hero'}], 'crew': [{'job': 'Director', 'id': 501, 'name': 'Dee Rector'}]}};
      case '/movie/100/videos':
        return {
          'results': [
            {'site': 'Vimeo', 'type': 'Trailer', 'official': true, 'key': 'vimeo1234', 'name': 'Not on YouTube', 'published_at': '2024-06-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Teaser', 'official': true, 'key': 'teaser12345', 'name': 'Teaser', 'published_at': '2024-05-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Trailer', 'official': false, 'key': 'fan12345678', 'name': 'Fan trailer', 'published_at': '2024-07-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'old12345678', 'name': 'Old trailer', 'published_at': '2023-01-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'new12345678', 'name': 'Official trailer', 'published_at': '2024-02-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Clip', 'official': true, 'key': 'clip1234567', 'name': 'A clip', 'published_at': '2024-08-01T00:00:00.000Z'},
            {'site': 'YouTube', 'type': 'Trailer', 'official': true, 'key': 'bad key!', 'name': 'Bad key', 'published_at': '2025-01-01T00:00:00.000Z'},
          ],
        };
      case '/tv/200/videos':
        return {'results': []};
      case '/movie/100/external_ids':
        return {'imdb_id': 'tt0100100'};
      case '/tv/200/external_ids':
        return {'imdb_id': null};
      case '/movie/100/reviews':
        return {
          'results': [
            {
              'author': 'Rae Reader',
              'content': 'A wonderful film.\r\n\r\n\r\n\r\nWould watch again. ${'Long text. ' * 80}',
              'created_at': '2024-03-03T10:00:00.000Z',
              'url': 'https://www.themoviedb.org/review/1',
              'author_details': {'rating': 8.0},
            },
            {'author': 'Older Owen', 'content': 'Fine.', 'created_at': '2023-01-01T10:00:00.000Z', 'author_details': {'rating': null}},
            {'author': 'Blank', 'content': '   ', 'created_at': '2024-01-01T10:00:00.000Z'},
          ],
        };
      case '/movie/100/watch/providers':
        return {
          'results': {
            'US': {
              'link': 'https://www.themoviedb.org/movie/100/watch',
              'flatrate': [
                {'provider_id': 8, 'provider_name': 'Netflix', 'logo_path': '/n.jpg'},
              ],
              'rent': [
                {'provider_id': 2, 'provider_name': 'Apple TV', 'logo_path': '/a.jpg'},
              ],
              'buy': [
                {'provider_id': 2, 'provider_name': 'Apple TV', 'logo_path': '/a.jpg'},
              ],
            },
            'IN': {
              'flatrate': [
                {'provider_id': 122, 'provider_name': 'Hotstar', 'logo_path': '/h.jpg'},
              ],
            },
          },
        };
      case '/tv/200/watch/providers':
        return {'results': {}};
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
            {
              'episode_number': 1,
              'name': 'Return',
              'runtime': 47,
              'overview': 'Everyone comes home, and nobody is glad.',
              'air_date': '2024-03-05',
              'vote_average': 8.46,
              'vote_count': 12,
              'crew': [
                {'name': 'Dee Director', 'job': 'Director'},
                {'name': 'Wil Writer', 'job': 'Writer'},
                {'name': 'Gaffer Gus', 'job': 'Gaffer'},
              ],
              'guest_stars': [
                {'name': 'Gia Guest'},
              ],
            },
            {'episode_number': 2, 'name': 'Finale', 'runtime': 52},
          ],
        };
      case '/search/person':
        return {
          'results': [
            {'id': 500, 'name': (q['query'] ?? '').isEmpty ? 'Ana Actor' : q['query']},
          ],
        };
      case '/person/500':
        return {
          'id': 500,
          'name': 'Ana Actor',
          'biography': 'Ana has acted for many years.',
          'known_for_department': 'Acting',
          'birthday': '1985-04-02',
          'place_of_birth': 'Lisbon, Portugal',
          'combined_credits': {
            'cast': [
              {...movieJson(100, 'Alpha Movie', date: '2020-01-01'), 'media_type': 'movie', 'character': 'The Hero'},
              {...tvJson(200, 'Beta Series', date: '2021-05-01'), 'media_type': 'tv', 'character': 'Mum'},
              {...movieJson(101, 'Gamma Movie', date: '2018-06-01'), 'media_type': 'movie', 'character': ''},
              {...tvJson(900, 'Late Night Chat', date: '2019-01-01'), 'media_type': 'tv', 'character': 'Self', 'genre_ids': [10767]},
            ],
            'crew': [
              {...movieJson(101, 'Gamma Movie', date: '2018-06-01'), 'media_type': 'movie', 'job': 'Director'},
              {...movieJson(101, 'Gamma Movie', date: '2018-06-01'), 'media_type': 'movie', 'job': 'Writer'},
              {...movieJson(100, 'Alpha Movie'), 'media_type': 'movie', 'job': 'Producer'},
            ],
          },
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
      final q = req.url.queryParameters;
      final regional = path == '/movie/now_playing' || q.containsKey('watch_region') || (path == '/discover/movie' && q.containsKey('with_original_language'));
      if (regional && (suggestionsFail?.call() ?? false)) return http.Response('{}', 503);
      if (picksFail && path == '/discover/movie' && !regional && !q.containsKey('primary_release_date.gte')) return http.Response('{}', 503);
      return http.Response(jsonEncode(route(path, req.url.queryParameters)), 200);
    }),
  );
}

/// A TMDB client that answers each path in [routes] with that JSON, and with an error while [down] says so.
Tmdb scriptedTmdb(Map<String, Object> routes, {bool Function()? down}) => Tmdb(
  key: 'testkey',
  client: MockClient((req) async {
    if (down?.call() ?? false) return http.Response('{}', 503);
    final path = req.url.path.replaceFirst('/3', '');
    final body = routes[path];
    return body == null ? http.Response('{}', 404) : http.Response(jsonEncode(body), 200);
  }),
);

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

/// ShowShelf reviews held in memory.
class FakeReviewStore implements ReviewStore {
  FakeReviewStore([List<UserReview> initial = const []]) : items = [...initial];
  final List<UserReview> items;
  bool failSave = false;

  /// When set, listing throws this (a Firestore permission error, say).
  Object? failList;

  @override
  bool get available => true;

  @override
  Future<List<UserReview>> list(String titleId) async {
    final e = failList;
    if (e != null) throw e;
    return [for (final r in items) if (r.titleId == titleId) r];
  }

  @override
  Future<void> save(UserReview r) async {
    if (failSave) throw Exception('offline');
    items.removeWhere((x) => x.titleId == r.titleId && x.uid == r.uid);
    items.add(UserReview(
      titleId: r.titleId,
      uid: r.uid,
      username: r.username,
      displayName: r.displayName,
      avatar: r.avatar,
      rating: r.rating,
      text: r.text,
      spoiler: r.spoiler,
      titleName: r.titleName,
      createdAt: DateTime.now(),
    ));
  }

  final List<ReviewReply> replies = [];
  int _nextReply = 1;

  /// When set, voting and replying throw (an offline write).
  bool failSocial = false;

  UserReview _find(UserReview r) => items.firstWhere((x) => x.id == r.id);

  @override
  Future<void> vote(UserReview review, String voter, int value) async {
    if (failSocial) throw Exception('offline');
    final i = items.indexWhere((x) => x.id == review.id);
    final votes = {...items[i].votes};
    value == 0 ? votes.remove(voter) : votes[voter] = value;
    items[i] = _find(review).withVotes(votes);
  }

  @override
  Future<List<ReviewReply>> repliesFor(String titleId) async => [for (final r in replies) if (r.titleId == titleId) r];

  @override
  Future<void> addReply(ReviewReply r) async {
    if (failSocial) throw Exception('offline');
    replies.add(ReviewReply(
      id: 'r${_nextReply++}',
      reviewId: r.reviewId,
      titleId: r.titleId,
      uid: r.uid,
      username: r.username,
      displayName: r.displayName,
      avatar: r.avatar,
      text: r.text,
      createdAt: DateTime.now(),
    ));
  }

  @override
  Future<void> deleteReply(String id) async => replies.removeWhere((x) => x.id == id);

  final List<ActivityItem> activity = [];
  int _nextActivity = 1;

  @override
  Future<void> notify(ActivityItem a) async {
    if (failSocial) throw Exception('offline');
    if (a.kind == 'like' && activity.any((x) => x.id == a.likeId)) throw Exception('already liked');
    activity.add(ActivityItem(
      id: a.kind == 'like' ? a.likeId : 'a${_nextActivity++}',
      to: a.to,
      from: a.from,
      kind: a.kind,
      targetType: a.targetType,
      targetId: a.targetId,
      titleId: a.titleId,
      titleName: a.titleName,
      username: a.username,
      displayName: a.displayName,
      avatar: a.avatar,
      snippet: a.snippet,
      createdAt: DateTime.now(),
    ));
  }

  @override
  Future<List<ActivityItem>> activityFor(String uid) async => [for (final a in activity.reversed) if (a.to == uid) a];

  @override
  Future<void> markActivityRead(List<ActivityItem> items) async {
    final ids = {for (final i in items) i.id};
    for (var i = 0; i < activity.length; i++) {
      final a = activity[i];
      if (ids.contains(a.id)) {
        activity[i] = ActivityItem(id: a.id, to: a.to, from: a.from, kind: a.kind, targetType: a.targetType, targetId: a.targetId, titleId: a.titleId, titleName: a.titleName, username: a.username, displayName: a.displayName, avatar: a.avatar, snippet: a.snippet, read: true, createdAt: a.createdAt);
      }
    }
  }

  @override
  Future<void> voteReply(ReviewReply reply, String voter, int value) async {
    if (failSocial) throw Exception('offline');
    final i = replies.indexWhere((x) => x.id == reply.id);
    final votes = {...replies[i].votes};
    value == 0 ? votes.remove(voter) : votes[voter] = value;
    replies[i] = replies[i].withVotes(votes);
  }

  @override
  Future<void> delete(String titleId, String uid) async {
    replies.removeWhere((x) => x.reviewId == '${titleId}_$uid');
    items.removeWhere((x) => x.titleId == titleId && x.uid == uid);
  }

  @override
  Future<void> deleteAllBy(String uid) async {
    final mine = {for (final r in items) if (r.uid == uid) r.id};
    replies.removeWhere((x) => mine.contains(x.reviewId) || x.uid == uid);
    activity.removeWhere((x) => x.to == uid);
    items.removeWhere((x) => x.uid == uid);
    follows.removeWhere((x) => x.follower == uid);
  }

  final List<Follow> follows = [];

  @override
  Future<void> follow(Follow f) async {
    if (failSocial) throw Exception('offline');
    follows.removeWhere((x) => x.id == f.id);
    follows.add(f);
  }

  @override
  Future<void> unfollow(String follower, String followee) async {
    if (failSocial) throw Exception('offline');
    follows.removeWhere((x) => x.follower == follower && x.followee == followee);
  }

  @override
  Future<List<Follow>> following(String uid) async => [for (final f in follows.reversed) if (f.follower == uid) f];

  @override
  Future<List<UserReview>> reviewsBy(List<String> uids, {int limit = 50}) async {
    final out = [for (final r in items) if (uids.contains(r.uid)) r];
    out.sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)));
    return out.take(limit).toList();
  }
}

/// Scripted position and place lookups, so tests need no device, GPS or network.
class FakePositionSource implements PositionSource {
  FakePositionSource([this.result = const PositionResult(LocationOutcome.ok, lat: 10.01, lng: 76.31)]);
  PositionResult result;
  int calls = 0;
  bool canOpenSettings = true;
  int settingsOpened = 0;

  @override
  Future<PositionResult> current() async {
    calls++;
    return result;
  }

  @override
  Future<bool> openSettings() async {
    settingsOpened++;
    return canOpenSettings;
  }
}

class FakeGeocoder implements ReverseGeocoder {
  FakeGeocoder([this.place = const GeoPlace('IN', admin: 'Kerala')]);
  GeoPlace? place;
  Object? error;
  final asked = <(double, double)>[];

  @override
  Future<GeoPlace?> lookup(double lat, double lng) async {
    asked.add((lat, lng));
    final e = error;
    if (e != null) throw e;
    return place;
  }
}

/// Installs a [RegionLocator] built from fakes for one test and puts the real one back afterwards.
(FakePositionSource, FakeGeocoder) fakeLocation({FakePositionSource? position, FakeGeocoder? geocoder}) {
  final p = position ?? FakePositionSource(), g = geocoder ?? FakeGeocoder();
  final before = RegionLocator.instance;
  RegionLocator.instance = RegionLocator(position: p, geocoder: g);
  addTearDown(() => RegionLocator.instance = before);
  return (p, g);
}

/// Lists held in memory, so tests need no Firestore.
class FakeListStore implements ListStore {
  FakeListStore([List<ShowList> initial = const []]) : lists = [...initial];
  final List<ShowList> lists;
  int _next = 1;

  @override
  bool get available => true;

  @override
  Future<List<ShowList>> mine(String uid) async => [for (final l in lists.reversed) if (l.owner == uid) l];

  @override
  Future<ShowList?> byId(String id) async {
    for (final l in lists) {
      if (l.id == id && l.isPublic) return l;
    }
    return null;
  }

  @override
  Future<ShowList> save(ShowList list) async {
    final saved = list.id.isEmpty ? list.copyWith(id: 'list${_next++}') : list;
    lists.removeWhere((x) => x.id == saved.id);
    lists.add(saved);
    return saved;
  }

  @override
  Future<void> delete(String id) async => lists.removeWhere((x) => x.id == id);

  @override
  Future<void> deleteAllBy(String uid) async => lists.removeWhere((x) => x.owner == uid);
}
