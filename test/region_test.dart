import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:showshelf/countries.dart';
import 'package:showshelf/data.dart';
import 'package:showshelf/haptics.dart';
import 'package:showshelf/main.dart';
import 'package:showshelf/profile.dart';
import 'package:showshelf/region.dart';
import 'package:showshelf/state.dart';
import 'package:showshelf/tmdb.dart';
import 'package:showshelf/ui/kit.dart';

import 'fakes.dart';

const tess = Profile(username: 'tester', displayName: 'Tess', avatar: 2);

Finder scroller() => find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;

/// Starts the app with the device language set to [locale] and [tmdb] as the catalogue.
Future<AppState> start(WidgetTester tester, {Tmdb? tmdb, Locale locale = const Locale('en', 'US'), AppState? state}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.localeTestValue = locale;
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  remoteShows.clear();
  addTearDown(remoteShows.clear);
  final before = Tmdb.instance;
  Tmdb.instance = tmdb ?? fakeTmdb();
  addTearDown(() => Tmdb.instance = before);
  final s = state ?? AppState();
  addTearDown(s.dispose);
  await tester.pumpWidget(ShowShelfApp(state: s, profile: tess));
  await tester.pumpAndSettle();
  return s;
}

Future<void> tapSeen(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Taps a [Tap] by calling its handler, for controls the long Home list can leave under the tab bar.
Future<void> tapDirect(WidgetTester tester, Finder text) async {
  final tap = tester.widget<Tap>(find.ancestor(of: text, matching: find.byType(Tap)).first);
  tap.onTap!();
  await tester.pumpAndSettle();
}

Future<void> toTop(WidgetTester tester) async {
  await tester.drag(scroller(), const Offset(0, 6000));
  await tester.pumpAndSettle();
}

/// Back to the top of the page, then down until [f] is on screen.
Future<void> scrollTo(WidgetTester tester, Finder f) async {
  await tester.drag(scroller(), const Offset(0, 6000));
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(f, 300, scrollable: scroller());
}

/// Profile, then Settings, then the Region row.
Future<void> openRegion(WidgetTester tester) async {
  await tester.tap(find.text('Profile').last);
  await tester.pumpAndSettle();
  await tester.scrollUntilVisible(find.text('Settings'), 300, scrollable: scroller());
  await tapSeen(tester, find.text('Settings'));
  await tester.scrollUntilVisible(find.text('Region'), 300, scrollable: scroller());
  await tapSeen(tester, find.text('Region'));
}

/// Turns "Use my location" on through the explanation dialog.
Future<void> switchOnLocation(WidgetTester tester) async {
  await tapSeen(tester, find.byType(SsSwitch));
  expect(find.text('Use your location?'), findsOneWidget);
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();
}

Tmdb regionalTmdb({List<Uri>? log, bool Function()? fail}) => fakeTmdb(
  log: log,
  suggestionsFail: fail,
  cinemas: [movieJson(700, 'Cinema One', poster: '/c1.jpg'), movieJson(701, 'Cinema Two', poster: '/c2.jpg'), movieJson(702, 'Cinema Bare')],
  streamingFilms: [movieJson(710, 'Stream Film', poster: '/s1.jpg')],
  streamingSeries: [tvJson(720, 'Stream Show', poster: '/s2.jpg')],
  localFilms: [movieJson(730, 'Local Film', poster: '/l1.jpg')],
);

void main() {
  setUpAll(() => Haptics.enabled = false);
  tearDownAll(() => Haptics.enabled = true);

  group('resolveRegion', () {
    test('a country chosen by hand wins over everything', () {
      final r = resolveRegion(manual: 'fr', useLocation: true, gpsCountry: 'IN', gpsAdmin: 'Kerala', device: 'GB');
      expect(r.country, 'FR');
      expect(r.source, RegionSource.manual);
      expect(r.admin, isNull);
    });

    test('the GPS result counts only while "Use my location" is on', () {
      final on = resolveRegion(useLocation: true, gpsCountry: 'in', gpsAdmin: ' Kerala ', device: 'GB');
      expect((on.country, on.admin, on.source), ('IN', 'Kerala', RegionSource.gps));
      final off = resolveRegion(useLocation: false, gpsCountry: 'IN', gpsAdmin: 'Kerala', device: 'GB');
      expect((off.country, off.source), ('GB', RegionSource.device));
      final noResult = resolveRegion(useLocation: true, device: 'GB');
      expect(noResult.source, RegionSource.device);
    });

    test('falls back to the device country, then to the US', () {
      expect(resolveRegion(device: 'jp').country, 'JP');
      for (final bad in [null, '', 'X', 'USA', '12']) {
        final r = resolveRegion(device: bad);
        expect((r.country, r.source), ('US', RegionSource.fallback));
      }
    });

    test('says what the suggestions are based on', () {
      expect(resolveRegion(manual: 'FR').basedOn, 'Based on the country you chose');
      expect(resolveRegion(useLocation: true, gpsCountry: 'IN').basedOn, 'Based on your location');
      expect(resolveRegion(device: 'GB').basedOn, 'Based on your device language');
      expect(resolveRegion().basedOn, 'Based on your device language');
    });
  });

  test('languages follow the country, and a known Indian state narrows them', () {
    expect(languagesFor('IN', 'Kerala'), ['ml']);
    expect(languagesFor('IN', 'Tamil Nadu'), ['ta']);
    expect(languagesFor('IN', 'Telangana'), ['te']);
    expect(languagesFor('IN', 'Andhra Pradesh'), ['te']);
    expect(languagesFor('IN', 'Karnataka'), ['kn']);
    expect(languagesFor('IN', 'Maharashtra'), ['mr']);
    expect(languagesFor('IN', 'Rajasthan'), ['hi']); // any other state
    expect(languagesFor('IN'), ['hi', 'ta', 'te']); // country only: its main languages
    expect(languagesFor('in', ''), ['hi', 'ta', 'te']);
    expect(languagesFor('JP'), ['ja']);
    expect(languagesFor('KR'), ['ko']);
    expect(languagesFor('FR'), ['fr']);
    expect(languagesFor('US'), isEmpty);
    expect(languagesFor('GB', 'England'), isEmpty);
    expect(languageName('ml'), 'Malayalam');
  });

  test('the country list can be searched by name or code', () {
    expect(searchCountries('').length, countryNames.length);
    expect(searchCountries('india').map((e) => e.key), ['IN']);
    expect(searchCountries('IN').map((e) => e.key), contains('IN'));
    expect(searchCountries('zzz'), isEmpty);
    expect(countryName('in'), 'India');
    expect(countryName('ZZ'), 'ZZ');
  });

  group('RegionLocator', () {
    RegionLocator locator(FakePositionSource p, FakeGeocoder g) => RegionLocator(position: p, geocoder: g);

    test('finds the country and state', () async {
      final g = FakeGeocoder();
      final fix = await locator(FakePositionSource(), g).locate();
      expect(fix.outcome, LocationOutcome.ok);
      expect((fix.place!.country, fix.place!.admin), ('IN', 'Kerala'));
      expect(g.asked, [(10.01, 76.31)]);
    });

    test('permission denied, denied for good, services off and timeout never reach the geocoder', () async {
      for (final o in [LocationOutcome.denied, LocationOutcome.deniedForever, LocationOutcome.servicesOff, LocationOutcome.timeout]) {
        final g = FakeGeocoder();
        final fix = await locator(FakePositionSource(PositionResult(o)), g).locate();
        expect(fix.outcome, o);
        expect(fix.place, isNull);
        expect(g.asked, isEmpty);
      }
    });

    test('a reverse-geocoding failure is a calm failure, not an exception', () async {
      final none = await locator(FakePositionSource(), FakeGeocoder(null)).locate();
      expect(none.outcome, LocationOutcome.failed);
      final boom = await locator(FakePositionSource(), FakeGeocoder()..error = Exception('offline')).locate();
      expect(boom.outcome, LocationOutcome.failed);
    });

    test('a position source that throws, or says ok without coordinates, is a failure', () async {
      final bad = await RegionLocator(position: _ThrowingPosition(), geocoder: FakeGeocoder()).locate();
      expect(bad.outcome, LocationOutcome.failed);
      final blank = await locator(FakePositionSource(const PositionResult(LocationOutcome.ok)), FakeGeocoder()).locate();
      expect(blank.outcome, LocationOutcome.failed);
    });

    test('every problem has a calm message and success has none', () {
      expect(locationMessage(LocationOutcome.ok), isNull);
      for (final o in LocationOutcome.values.where((o) => o != LocationOutcome.ok)) {
        expect(locationMessage(o), contains('device language'));
      }
    });
  });

  group('BigDataCloudGeocoder', () {
    Future<(GeoPlace?, Uri)> ask(http.Response Function() answer) async {
      late Uri seen;
      final g = BigDataCloudGeocoder(
        client: MockClient((req) async {
          seen = req.url;
          return answer();
        }),
      );
      return (await g.lookup(10.0123, 76.3099), seen);
    }

    test('sends only rounded coordinates and reads only the country and state', () async {
      final (place, url) = await ask(() => http.Response(jsonEncode({'countryCode': 'in', 'principalSubdivision': 'Kerala', 'city': 'Kochi', 'latitude': 10.01}), 200));
      expect((place!.country, place.admin), ('IN', 'Kerala'));
      expect(url.host, 'api.bigdatacloud.net');
      expect(url.scheme, 'https');
      expect(url.queryParameters, {'latitude': '10.01', 'longitude': '76.31', 'localityLanguage': 'en'});
    });

    test('answers null for an error, junk, or a missing country', () async {
      expect((await ask(() => http.Response('{}', 402))).$1, isNull);
      expect((await ask(() => http.Response('not json', 200))).$1, isNull);
      expect((await ask(() => http.Response('[]', 200))).$1, isNull);
      expect((await ask(() => http.Response(jsonEncode({'countryCode': ''}), 200))).$1, isNull);
      expect((await ask(() => http.Response(jsonEncode({'countryCode': 'IN', 'principalSubdivision': ' '}), 200))).$1!.admin, isNull);
    });
  });

  group('AppState region', () {
    test('keeps only the country and state, turns off cleanly, and syncs without coordinates', () {
      final s = AppState();
      addTearDown(s.dispose);
      s.setGpsRegion(const GeoPlace('in', admin: 'Kerala'));
      expect((s.useLocation, s.gpsCountry, s.gpsAdmin), (true, 'IN', 'Kerala'));
      expect(s.region.source, RegionSource.gps);
      final saved = s.toCloud()['region'] as Map;
      expect(saved.keys.toSet(), {'manual', 'useLocation', 'gpsCountry', 'gpsAdmin'});

      final back = AppState()..applyCloud(jsonDecode(jsonEncode(s.toCloud())) as Map<String, dynamic>);
      addTearDown(back.dispose);
      expect((back.useLocation, back.gpsCountry, back.gpsAdmin), (true, 'IN', 'Kerala'));

      s.clearGpsRegion();
      expect((s.useLocation, s.gpsCountry, s.gpsAdmin), (false, null, null));
      expect(s.region.source, isNot(RegionSource.gps));
    });

    test('a chosen country wins, and "use device setting" clears the choice and the location', () {
      final s = AppState();
      addTearDown(s.dispose);
      s.setGpsRegion(const GeoPlace('IN', admin: 'Kerala'));
      s.setRegionManual('fr');
      expect((s.region.country, s.region.source), ('FR', RegionSource.manual));
      s.useDeviceRegion();
      expect((s.regionManual, s.useLocation, s.gpsCountry, s.gpsAdmin), (null, false, null, null));
      expect(s.region.source, isNot(RegionSource.manual));
    });

    test('an old saved library with no region loads as before', () {
      final s = AppState()..applyCloud({'v': 1, 'dark': false});
      addTearDown(s.dispose);
      expect((s.regionManual, s.useLocation, s.gpsCountry), (null, false, null));
    });
  });

  group('Tmdb suggestions', () {
    test('now in cinemas asks for the country and keeps titles with a poster', () async {
      final log = <Uri>[];
      final t = regionalTmdb(log: log);
      final shows = await t.nowInCinemas('in');
      expect(shows.map((s) => s.title), ['Cinema One', 'Cinema Two']);
      expect(log.single.path, '/3/movie/now_playing');
      expect(log.single.queryParameters['region'], 'IN');
      await t.nowInCinemas('IN'); // kept for the session
      expect(log, hasLength(1));
    });

    test('popular on streaming mixes films and series on subscription services in the country', () async {
      final log = <Uri>[];
      final shows = await regionalTmdb(log: log).popularOnStreaming('GB');
      expect(shows.map((s) => s.title), ['Stream Film', 'Stream Show']);
      expect(log.map((u) => u.path).toSet(), {'/3/discover/movie', '/3/discover/tv'});
      for (final u in log) {
        expect(u.queryParameters['watch_region'], 'GB');
        expect(u.queryParameters['with_watch_monetization_types'], 'flatrate');
        expect(u.queryParameters['sort_by'], 'popularity.desc');
      }
    });

    test('local picks ask once per language, and a known state asks for just its language', () async {
      final log = <Uri>[];
      final t = regionalTmdb(log: log);
      await t.localPicks('IN', 'Kerala');
      expect(log.map((u) => u.queryParameters['with_original_language']), ['ml']);
      log.clear();
      await t.localPicks('IN');
      expect(log.map((u) => u.queryParameters['with_original_language']).toSet(), {'hi', 'ta', 'te'});
      log.clear();
      await t.localPicks('IN'); // cached per country
      expect(log, isEmpty);
    });

    test('a country with no language row asks nothing and returns nothing', () async {
      final log = <Uri>[];
      expect(await regionalTmdb(log: log).localPicks('US'), isEmpty);
      expect(log, isEmpty);
    });

    test('a failure returns an empty list, keeps the reason, and a retry can succeed', () async {
      var down = true;
      final t = regionalTmdb(fail: () => down);
      expect(await t.nowInCinemas('US'), isEmpty);
      expect(t.suggestionError(Tmdb.suggestionKey('cinemas', 'US')), 'TMDB answered with error 503.');
      down = false;
      expect(await t.nowInCinemas('US'), isNotEmpty);
      expect(t.suggestionError(Tmdb.suggestionKey('cinemas', 'US')), isNull);
    });

    test('with no TMDB key nothing is requested and nothing throws', () async {
      final t = Tmdb(key: '');
      expect(await t.nowInCinemas('US'), isEmpty);
      expect(await t.popularOnStreaming('US'), isEmpty);
      expect(await t.localPicks('IN'), isEmpty);
    });
  });

  group('suggestion rows', () {
    testWidgets('home shows the rows for the device country and hides titles already on the shelf', (tester) async {
      final s = await start(tester, tmdb: regionalTmdb(), locale: const Locale('en', 'IN'));
      await tester.scrollUntilVisible(find.text('Cinema One'), 300, scrollable: scroller());
      expect(find.text('In cinemas in India'), findsOneWidget);
      expect(find.text('Cinema Bare'), findsNothing); // no poster
      await tester.scrollUntilVisible(find.text('Stream Film'), 300, scrollable: scroller());
      expect(find.text('Popular on streaming in India'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Local Film'), 300, scrollable: scroller());
      expect(find.text('Popular in Hindi, Tamil, Telugu'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Based on your device language'), 300, scrollable: scroller());

      s.setStatus('m700', 'plan');
      await tester.pumpAndSettle();
      await scrollTo(tester, find.text('Cinema Two'));
      expect(find.text('Cinema One'), findsNothing);
      expect(find.text('Cinema Two'), findsOneWidget);
    });

    testWidgets('Discover shows them too, and countries with no language have no language row', (tester) async {
      await start(tester, tmdb: regionalTmdb());
      await tester.tap(find.text('Discover').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Cinema One'), 300, scrollable: scroller());
      expect(find.text('In cinemas in United States'), findsOneWidget);
      expect(find.textContaining('Popular in '), findsNothing);
    });

    testWidgets('without a TMDB key there are no rows', (tester) async {
      await start(tester, tmdb: Tmdb(key: ''));
      expect(find.textContaining('In cinemas in'), findsNothing);
      expect(find.textContaining('Based on'), findsNothing);
    });

    testWidgets('a row that fails says why and offers Try again', (tester) async {
      var down = true;
      await start(tester, tmdb: regionalTmdb(fail: () => down));
      await tester.scrollUntilVisible(find.text('In cinemas in United States'), 300, scrollable: scroller());
      await tester.drag(scroller(), const Offset(0, -200));
      await tester.pumpAndSettle();
      expect(find.text('TMDB answered with error 503.'), findsWidgets);
      expect(find.text('Try again'), findsWidgets);
      down = false;
      await tapDirect(tester, find.text('Try again').first);
      await scrollTo(tester, find.text('Cinema One'));
      expect(find.text('Cinema One'), findsOneWidget);
    });

    testWidgets('nothing asks for location on launch', (tester) async {
      final (position, geocoder) = fakeLocation();
      await start(tester, tmdb: regionalTmdb());
      await tester.scrollUntilVisible(find.text('Cinema One'), 300, scrollable: scroller());
      expect(position.calls, 0);
      expect(geocoder.asked, isEmpty);
    });

    testWidgets('"Improve suggestions" explains first, then uses the location result', (tester) async {
      final (position, _) = fakeLocation();
      final log = <Uri>[];
      final s = await start(tester, tmdb: regionalTmdb(log: log));
      await tester.scrollUntilVisible(find.text('Improve suggestions'), 300, scrollable: scroller());
      await tapDirect(tester, find.text('Improve suggestions'));
      expect(find.text('Use your location?'), findsOneWidget);
      expect(position.calls, 0); // the explanation comes before any request
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(position.calls, 1);
      expect(s.region.source, RegionSource.gps);
      await scrollTo(tester, find.text('Cinema One'));
      expect(find.text('In cinemas in India'), findsOneWidget);
      await tester.scrollUntilVisible(find.textContaining('Based on your location'), 300, scrollable: scroller());
      expect(find.text('Improve suggestions'), findsNothing);
      await scrollTo(tester, find.text('Popular in Malayalam'));
      expect(log.any((u) => u.queryParameters['with_original_language'] == 'ml'), isTrue);
    });

    testWidgets('saying "Not now" asks for nothing', (tester) async {
      final (position, _) = fakeLocation();
      final s = await start(tester, tmdb: regionalTmdb());
      await tester.scrollUntilVisible(find.text('Improve suggestions'), 300, scrollable: scroller());
      await tapDirect(tester, find.text('Improve suggestions'));
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(position.calls, 0);
      expect(s.useLocation, isFalse);
    });

    testWidgets('a refused location leaves the suggestions as they were and says so calmly', (tester) async {
      fakeLocation(position: FakePositionSource(const PositionResult(LocationOutcome.denied)));
      final s = await start(tester, tmdb: regionalTmdb());
      await tester.scrollUntilVisible(find.text('Improve suggestions'), 300, scrollable: scroller());
      await tapDirect(tester, find.text('Improve suggestions'));
      await tester.tap(find.text('Continue'));
      await tester.pump();
      expect(find.textContaining('Location was not allowed'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(s.region.source, isNot(RegionSource.gps));
      await scrollTo(tester, find.text('Cinema One'));
      expect(find.text('In cinemas in United States'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2)); // let the toast's timer finish so none is left pending
    });
  });

  group('Region in Settings', () {
    testWidgets('the Settings row shows the country and where it comes from', (tester) async {
      await start(tester, tmdb: regionalTmdb());
      await tester.tap(find.text('Profile').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Settings'), 300, scrollable: scroller());
      await tapSeen(tester, find.text('Settings'));
      expect(find.text('Region'), findsOneWidget);
      expect(find.text('United States, from your device'), findsOneWidget);
    });

    testWidgets('a device language with no country shows the default', (tester) async {
      final s = await start(tester, tmdb: regionalTmdb(), locale: const Locale('en'));
      expect((s.region.country, s.region.source), ('US', RegionSource.fallback));
    });

    testWidgets('Use my location explains, finds the country, and turning it off deletes the result', (tester) async {
      final (position, geocoder) = fakeLocation();
      final s = await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      expect(position.calls, 0);
      await switchOnLocation(tester);
      expect(position.calls, 1);
      expect(geocoder.asked, hasLength(1));
      expect((s.useLocation, s.gpsCountry, s.gpsAdmin), (true, 'IN', 'Kerala'));
      await toTop(tester);
      expect(find.textContaining('India, from your location'), findsOneWidget);

      await tapSeen(tester, find.byType(SsSwitch));
      expect((s.useLocation, s.gpsCountry, s.gpsAdmin), (false, null, null));
      await toTop(tester);
      expect(find.textContaining('United States, from your device'), findsOneWidget);
    });

    testWidgets('permission denied: a calm message, no change, the switch stays off', (tester) async {
      fakeLocation(position: FakePositionSource(const PositionResult(LocationOutcome.denied)));
      final s = await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      await switchOnLocation(tester);
      expect(find.text(locationMessage(LocationOutcome.denied)!), findsOneWidget);
      expect(find.text('Open settings'), findsNothing);
      expect(s.useLocation, isFalse);
    });

    testWidgets('denied for good: offers to open the settings, and says what to do in a browser', (tester) async {
      final (position, _) = fakeLocation(position: FakePositionSource(const PositionResult(LocationOutcome.deniedForever)));
      await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      await switchOnLocation(tester);
      expect(find.text('Open settings'), findsOneWidget);
      await tapSeen(tester, find.text('Open settings'));
      expect(position.settingsOpened, 1);
      expect(find.textContaining('browser'), findsNothing);

      position.canOpenSettings = false;
      await tapSeen(tester, find.text('Open settings'));
      expect(find.textContaining("browser's site settings"), findsOneWidget);
    });

    testWidgets('location off, a timeout and a failed lookup each fall back to the device language', (tester) async {
      for (final o in [LocationOutcome.servicesOff, LocationOutcome.timeout, LocationOutcome.failed]) {
        fakeLocation(position: FakePositionSource(PositionResult(o)));
        final s = await start(tester, tmdb: regionalTmdb());
        await openRegion(tester);
        await switchOnLocation(tester);
        expect(find.text(locationMessage(o)!), findsOneWidget);
        expect(s.region.source, RegionSource.device);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a failing reverse geocoder leaves the device language in place', (tester) async {
      fakeLocation(geocoder: FakeGeocoder()..error = Exception('offline'));
      final s = await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      await switchOnLocation(tester);
      expect(find.text(locationMessage(LocationOutcome.failed)!), findsOneWidget);
      expect(s.useLocation, isFalse);
      expect(s.gpsCountry, isNull);
    });

    testWidgets('choosing a country by hand wins over location, and Use device setting undoes both', (tester) async {
      fakeLocation();
      final s = await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      await switchOnLocation(tester);
      expect(s.region.country, 'IN');

      await tester.enterText(find.byType(TextField), 'indones');
      await tester.pumpAndSettle();
      expect(find.text('India'), findsNothing);
      await tapSeen(tester, find.text('Indonesia'));
      expect((s.region.country, s.region.source), ('ID', RegionSource.manual));
      await toTop(tester);
      expect(find.textContaining('Indonesia, chosen by you'), findsOneWidget);

      await tapSeen(tester, find.text('Use device setting'));
      expect(s.region.source, RegionSource.device);
      expect((s.useLocation, s.regionManual, s.gpsCountry), (false, null, null));
    });

    testWidgets('a search with no match says so', (tester) async {
      await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pumpAndSettle();
      expect(find.text('No country matches that.'), findsOneWidget);
    });

    testWidgets('the privacy text says what is sent and what is kept', (tester) async {
      await start(tester, tmdb: regionalTmdb());
      await openRegion(tester);
      await tester.scrollUntilVisible(find.text('Privacy'), 300, scrollable: scroller());
      expect(find.textContaining('not stored or synced'), findsOneWidget);
      expect(find.textContaining('cannot tell you what is showing near you'), findsOneWidget);
    });
  });
}

class _ThrowingPosition implements PositionSource {
  @override
  Future<PositionResult> current() => throw StateError('no sensor');

  @override
  Future<bool> openSettings() async => false;
}
