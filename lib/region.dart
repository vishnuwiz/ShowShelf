import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'countries.dart';

/// Where the person's suggestions come from, in the order [resolveRegion] prefers them.
enum RegionSource { manual, gps, device, fallback }

/// The country (and, from GPS, the state) that suggestions are tuned to.
///
/// What this can and cannot do: TMDB has no city or cinema data. Location only improves the country
/// and, for a few countries, the language to prefer. ShowShelf does not know which cinemas are near
/// you and shows no showtimes; real showtimes would need a separate paid data service.
class Region {
  const Region(this.country, this.source, {this.admin});

  /// ISO 3166-1 alpha-2 code, upper case.
  final String country;

  /// State or region name from the reverse-geocoding lookup. Only set when [source] is [RegionSource.gps].
  final String? admin;
  final RegionSource source;

  String get name => countryName(country);

  /// One line saying what the suggestions are based on.
  String get basedOn => switch (source) {
    RegionSource.manual => 'Based on the country you chose',
    RegionSource.gps => 'Based on your location',
    RegionSource.device || RegionSource.fallback => 'Based on your device language',
  };

  /// The same, as the value shown on the Settings row.
  String get sourceLabel => switch (source) {
    RegionSource.manual => 'chosen by you',
    RegionSource.gps => 'from your location',
    RegionSource.device => 'from your device',
    RegionSource.fallback => 'default',
  };

  @override
  bool operator ==(Object other) => other is Region && other.country == country && other.admin == admin && other.source == source;

  @override
  int get hashCode => Object.hash(country, admin, source);
}

bool _isCode(String? v) => v != null && RegExp(r'^[A-Za-z]{2}$').hasMatch(v);

/// The country of the device's language setting, or null when it has none.
String? deviceCountry() {
  final code = WidgetsBinding.instance.platformDispatcher.locale.countryCode;
  return _isCode(code) ? code!.toUpperCase() : null;
}

/// Picks the region, in this order: (a) a country chosen by hand, (b) the last GPS result, only while
/// "Use my location" is on, (c) the device language's country, (d) 'US'.
Region resolveRegion({String? manual, bool useLocation = false, String? gpsCountry, String? gpsAdmin, String? device}) {
  if (_isCode(manual)) return Region(manual!.toUpperCase(), RegionSource.manual);
  if (useLocation && _isCode(gpsCountry)) {
    final admin = gpsAdmin?.trim();
    return Region(gpsCountry!.toUpperCase(), RegionSource.gps, admin: admin == null || admin.isEmpty ? null : admin);
  }
  if (_isCode(device)) return Region(device!.toUpperCase(), RegionSource.device);
  return const Region('US', RegionSource.fallback);
}

// ---- languages ----

/// Likely original languages (ISO 639-1) of the films people in a country watch, most common first.
/// Used for the "Popular in ..." row. Countries where English is the main language are left out on
/// purpose: TMDB's catalogue is mostly English already, so a language row would add nothing.
/// Small on purpose; add a line to extend it.
const _countryLanguages = <String, List<String>>{
  'IN': ['hi', 'ta', 'te'],
  'JP': ['ja'],
  'KR': ['ko'],
  'FR': ['fr'],
  'DE': ['de'],
  'ES': ['es'],
  'IT': ['it'],
  'BR': ['pt'],
  'MX': ['es'],
  'CN': ['zh'],
  'TR': ['tr'],
  'RU': ['ru'],
  'TH': ['th'],
  'ID': ['id'],
};

/// India's states (lower case) to the language of the local film industry. With a state we know,
/// one language replaces the country list; any other Indian state falls back to Hindi.
const _stateLanguages = <String, Map<String, String>>{
  'IN': {
    'kerala': 'ml',
    'tamil nadu': 'ta',
    'telangana': 'te',
    'andhra pradesh': 'te',
    'karnataka': 'kn',
    'maharashtra': 'mr',
  },
};

/// Languages to look for in [country]; with [admin] (a state from GPS) a known state narrows it to one.
List<String> languagesFor(String country, [String? admin]) {
  final code = country.toUpperCase();
  final states = _stateLanguages[code];
  if (states != null && admin != null && admin.trim().isNotEmpty) return [states[admin.trim().toLowerCase()] ?? 'hi'];
  return _countryLanguages[code] ?? const [];
}

const _languageNames = {
  'hi': 'Hindi', 'ta': 'Tamil', 'te': 'Telugu', 'ml': 'Malayalam', 'kn': 'Kannada', 'mr': 'Marathi', 'ja': 'Japanese', 'ko': 'Korean',
  'fr': 'French', 'de': 'German', 'es': 'Spanish', 'it': 'Italian', 'pt': 'Portuguese', 'zh': 'Chinese', 'tr': 'Turkish', 'ru': 'Russian',
  'th': 'Thai', 'id': 'Indonesian',
};

String languageName(String code) => _languageNames[code] ?? code;

// ---- finding the person ----

/// How a lookup ended. Every outcome other than [ok] leaves the app on the device language.
enum LocationOutcome { ok, denied, deniedForever, servicesOff, timeout, failed }

/// A coarse reading from the device. [lat] and [lng] are used once for the lookup and never stored.
class PositionResult {
  const PositionResult(this.outcome, {this.lat, this.lng});
  final LocationOutcome outcome;
  final double? lat, lng;
}

/// Asks the platform for one low-accuracy reading. Faked in tests.
abstract class PositionSource {
  Future<PositionResult> current();

  /// Opens the app's (or the browser's) settings so a blocked permission can be changed.
  /// False when the platform cannot, as in a browser.
  Future<bool> openSettings();
}

/// What the reverse-geocoding lookup found. Only these two fields are ever kept.
class GeoPlace {
  const GeoPlace(this.country, {this.admin});
  final String country;
  final String? admin;
}

/// Turns coordinates into a country and state. Faked in tests.
abstract class ReverseGeocoder {
  /// Null when the service cannot say.
  Future<GeoPlace?> lookup(double lat, double lng);
}

/// [LocationOutcome.ok] comes with a [place]; every other outcome comes without one.
class LocationFix {
  const LocationFix(this.outcome, [this.place]);
  final LocationOutcome outcome;
  final GeoPlace? place;
}

/// The one place that finds where the person is. Opt-in only: nothing calls this until the person
/// taps "Use my location" or the "Improve suggestions" prompt.
class RegionLocator {
  RegionLocator({PositionSource? position, ReverseGeocoder? geocoder})
    : position = position ?? GeolocatorPositionSource(),
      geocoder = geocoder ?? BigDataCloudGeocoder();

  /// Tests replace it with fakes.
  static RegionLocator instance = RegionLocator();

  final PositionSource position;
  final ReverseGeocoder geocoder;

  Future<LocationFix> locate() async {
    final PositionResult fix;
    try {
      fix = await position.current();
    } catch (e) {
      debugPrint('ShowShelf location: $e');
      return const LocationFix(LocationOutcome.failed);
    }
    final lat = fix.lat, lng = fix.lng;
    if (fix.outcome != LocationOutcome.ok || lat == null || lng == null) {
      return LocationFix(fix.outcome == LocationOutcome.ok ? LocationOutcome.failed : fix.outcome);
    }
    try {
      final place = await geocoder.lookup(lat, lng);
      if (place == null) return const LocationFix(LocationOutcome.failed);
      return LocationFix(LocationOutcome.ok, place);
    } catch (e) {
      debugPrint('ShowShelf geocoding: $e');
      return const LocationFix(LocationOutcome.failed);
    }
  }
}

/// A calm, one-line message for an outcome that did not work, or null for [LocationOutcome.ok].
String? locationMessage(LocationOutcome o) => switch (o) {
  LocationOutcome.ok => null,
  LocationOutcome.denied => 'Location was not allowed. Using your device language instead.',
  LocationOutcome.deniedForever => 'Location is blocked for ShowShelf. Using your device language instead.',
  LocationOutcome.servicesOff => 'Location is turned off on this device. Using your device language instead.',
  LocationOutcome.timeout => 'Could not find your location in time. Using your device language instead.',
  LocationOutcome.failed => 'Could not work out your country. Using your device language instead.',
};

/// geolocator on Android, iOS and the web: one coarse reading, no background or continuous tracking.
class GeolocatorPositionSource implements PositionSource {
  @override
  Future<PositionResult> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) return const PositionResult(LocationOutcome.servicesOff);
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.deniedForever) return const PositionResult(LocationOutcome.deniedForever);
    if (permission == LocationPermission.denied || permission == LocationPermission.unableToDetermine) {
      return const PositionResult(LocationOutcome.denied);
    }
    try {
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 8)),
      );
      return PositionResult(LocationOutcome.ok, lat: p.latitude, lng: p.longitude);
    } on TimeoutException {
      return const PositionResult(LocationOutcome.timeout);
    }
  }

  @override
  Future<bool> openSettings() async {
    try {
      return await Geolocator.openAppSettings();
    } catch (_) {
      return false; // browsers have no such page
    }
  }
}

/// Reverse geocoding with BigDataCloud's free client-side endpoint: no key, plain HTTPS from Dart, so it
/// works the same on Android, iOS and the web. Only the coordinates are sent, and only country and state
/// are read back.
///
/// Its fair-use policy asks that the call is made from the device, with its current position (not stored
/// or someone else's coordinates, and not relayed through a server), and says abuse can get an IP
/// blocked (HTTP 402). It states no numeric limit. ShowShelf calls it once, when the person asks.
class BigDataCloudGeocoder implements ReverseGeocoder {
  BigDataCloudGeocoder({http.Client? client}) : _client = client ?? http.Client();
  final http.Client _client;

  @override
  Future<GeoPlace?> lookup(double lat, double lng) async {
    final uri = Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client', {
      'latitude': lat.toStringAsFixed(2), // about 1 km: enough for a state, and no more than needed
      'longitude': lng.toStringAsFixed(2),
      'localityLanguage': 'en',
    });
    final res = await _client.get(uri).timeout(const Duration(seconds: 8));
    if (res.statusCode != 200) return null;
    final Object? j;
    try {
      j = jsonDecode(res.body);
    } on FormatException {
      return null;
    }
    if (j is! Map) return null;
    final code = j['countryCode'];
    if (code is! String || !_isCode(code)) return null;
    final admin = j['principalSubdivision'];
    return GeoPlace(code.toUpperCase(), admin: admin is String && admin.trim().isNotEmpty ? admin.trim() : null);
  }
}
