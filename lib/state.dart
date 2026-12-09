import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'cloud_store.dart';
import 'data.dart';
import 'haptics.dart';
import 'region.dart';

/// Whole-app state: the signed-in person's library and the UI around it.
/// Starts empty; [restore] fills it from their Firestore document.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState({this.cloud}) : loading = cloud != null;

  /// Online copy of the library. Null means the app runs on this device only.
  final CloudStore? cloud;

  /// True until the saved library has been read.
  bool loading;

  bool dark = true;

  /// Vibration on taps and celebrations. Saved with the library.
  bool haptics = true;

  /// Region for suggestions. [regionManual] is a country chosen by hand; [useLocation] is the opt-in for
  /// GPS, and [gpsCountry] and [gpsAdmin] are what the last lookup found. Only country and state are
  /// kept: coordinates are never stored or synced. Saved with the library like the theme.
  String? regionManual;
  bool useLocation = false;
  String? gpsCountry, gpsAdmin;
  int tab = 0; // 0 home, 1 discover, 2 library, 3 calendar, 4 profile
  int tabEpoch = 0; // bumps on every tab tap so the tab's stack resets

  // Library
  String libTab = 'all';
  bool libGrid = true;
  String libSort = 'recent';

  final Set<String> watched = {};
  final Map<String, String> status = {};
  final Map<String, int> ratings = {};
  final Set<String> reminders = {};
  List<String> recents = [];

  /// When each title was last changed (ms since epoch), for "recent" ordering.
  final Map<String, int> touched = {};

  /// When each watched episode (by [epKey]) and each completed film (by id) was marked, ms since
  /// epoch. Titles marked before dates were recorded have no entry, so the stats leave them out of
  /// months and streaks.
  final Map<String, int> watchedAt = {};

  // Home "continue watching"
  bool marking = false;

  // Overlays
  String toast = '';
  String celebrate = '';

  /// Bumps each time a whole series is finished; the confetti layer plays once per value.
  int confettiEpoch = 0;
  bool confetti = false;

  final List<Timer> _timers = [];
  Timer? _toastTimer, _celebrateTimer, _confettiTimer, _saveTimer;
  bool _ready = false, _dirty = false, _observing = false;

  void _later(Duration d, VoidCallback fn) {
    _timers.add(
      Timer(d, () {
        fn();
        notifyListeners();
      }),
    );
  }

  void _set(VoidCallback fn) {
    fn();
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    for (final t in [..._timers, _toastTimer, _celebrateTimer, _confettiTimer, _saveTimer]) {
      t?.cancel();
    }
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ---- cloud sync ----

  /// Loads the saved library, then keeps it saved. A user with nothing saved
  /// yet uploads what is on screen.
  Future<void> restore() async {
    final c = cloud;
    if (c == null) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
    try {
      final saved = await c.load();
      if (_disposed) return;
      if (saved == null) {
        _dirty = true;
      } else {
        applyCloud(saved);
      }
    } catch (e) {
      debugPrint('ShowShelf: could not load saved library: $e');
    }
    if (_disposed) return;
    _set(() => loading = false);
    _ready = true;
    if (_dirty) _changed();
  }

  /// Call after every change worth keeping. Saves once, shortly after the
  /// last change, so a burst of taps costs a single write.
  /// True while the account is being deleted, so nothing is written back online.
  bool _savingPaused = false;
  void pauseSaving() {
    _savingPaused = true;
    _saveTimer?.cancel();
  }

  void resumeSaving() => _savingPaused = false;

  void _changed() {
    if (cloud == null || _savingPaused) return;
    _dirty = true;
    if (!_ready) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1500), flush);
  }

  /// True while a change has not reached the online copy yet (always false without one).
  bool get hasUnsaved => _dirty;

  /// Saves right now if there is anything unsaved.
  Future<void> flush() async {
    final c = cloud;
    if (c == null || !_dirty || _savingPaused) return;
    _saveTimer?.cancel();
    _dirty = false;
    try {
      await c.save(toCloud());
    } catch (e) {
      _dirty = true;
      debugPrint('ShowShelf: save failed, will retry on the next change: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.detached) unawaited(flush());
  }

  /// The document that is stored online.
  Map<String, dynamic> toCloud() {
    final byShow = <String, List<String>>{};
    for (final k in watched) {
      final last = k.lastIndexOf('-');
      final split = k.lastIndexOf('-', last - 1);
      byShow.putIfAbsent(k.substring(0, split), () => []).add(k.substring(split + 1));
    }
    return {
      'v': 1,
      'dark': dark,
      'haptics': haptics,
      'region': {'manual': regionManual, 'useLocation': useLocation, 'gpsCountry': gpsCountry, 'gpsAdmin': gpsAdmin},
      'status': Map<String, String>.of(status),
      'ratings': Map<String, int>.of(ratings),
      'watched': {
        for (final e in byShow.entries) e.key: (e.value..sort()),
      },
      'reminders': (reminders.toList()..sort()),
      'recents': List<String>.of(recents),
      'touched': Map<String, int>.of(touched),
      'watchedAt': Map<String, int>.of(watchedAt),
      // Searched titles in the library, so they can be shown again after a restart.
      'shows': {
        for (final t in remoteShows.values)
          if (t.detailed && (status.containsKey(t.id) || ratings.containsKey(t.id) || watched.any((k) => k.startsWith('${t.id}-')))) t.id: t.toJson(),
      },
    };
  }

  /// Replaces local data with a document from [toCloud].
  void applyCloud(Map<String, dynamic> d) {
    Map<String, dynamic> map(Object? o) => o is Map ? Map<String, dynamic>.from(o) : <String, dynamic>{};
    List<String> list(Object? o, List<String> fallback) => o is List ? List<String>.from(o) : fallback;

    // Only titles whose TMDB data was saved can be shown. Anything else (ids from the old
    // built-in catalogue) is skipped so it does not inflate counts or linger unseen.
    for (final e in map(d['shows']).entries) {
      try {
        remoteShows[e.key] = Show.fromJson(Map<String, dynamic>.from(e.value as Map));
      } catch (err) {
        debugPrint('ShowShelf: skipped saved title ${e.key}: $err');
      }
    }
    final known = remoteShows.keys.toSet();

    dark = d['dark'] as bool? ?? dark;
    haptics = Haptics.on = d['haptics'] as bool? ?? haptics;
    final reg = map(d['region']);
    regionManual = reg['manual'] is String ? reg['manual'] as String : null;
    useLocation = reg['useLocation'] == true;
    gpsCountry = reg['gpsCountry'] is String ? reg['gpsCountry'] as String : null;
    gpsAdmin = reg['gpsAdmin'] is String ? reg['gpsAdmin'] as String : null;
    status
      ..clear()
      ..addAll({for (final e in map(d['status']).entries) if (known.contains(e.key)) e.key: e.value as String});
    ratings
      ..clear()
      ..addAll({for (final e in map(d['ratings']).entries) if (known.contains(e.key)) e.key: (e.value as num).toInt()});
    watched.clear();
    for (final e in map(d['watched']).entries) {
      if (!known.contains(e.key)) continue;
      for (final r in list(e.value, const [])) {
        watched.add('${e.key}-$r');
      }
    }
    reminders
      ..clear()
      ..addAll(list(d['reminders'], const []));
    recents = list(d['recents'], recents);
    touched
      ..clear()
      ..addAll({for (final e in map(d['touched']).entries) if (known.contains(e.key) && e.value is num) e.key: (e.value as num).toInt()});
    watchedAt
      ..clear()
      ..addAll({
        for (final e in map(d['watchedAt']).entries)
          if (e.value is num && (watched.contains(e.key) || status[e.key] == 'completed')) e.key: (e.value as num).toInt(),
      });
  }

  // ---- derived ----

  /// Titles on the shelf, most recently changed first.
  List<Show> get library {
    final list = [for (final id in status.keys) ?remoteShows[id]];
    list.sort((a, b) => (touched[b.id] ?? 0).compareTo(touched[a.id] ?? 0));
    return list;
  }

  /// The series to continue: the most recently changed one being watched that has an episode left.
  Show? get current {
    for (final t in library) {
      if (!t.isMovie && status[t.id] == 'watching' && nextEp(t) != null) return t;
    }
    return null;
  }

  bool isWatched(String id, int s, int e) => watched.contains(epKey(id, s, e));

  int watchedCount(Show t) {
    var n = 0;
    for (var s = 1; s <= t.seasons.length; s++) {
      for (var e = 1; e <= t.seasons[s - 1]; e++) {
        if (isWatched(t.id, s, e)) n++;
      }
    }
    return n;
  }

  ({int s, int e})? nextEp(Show t) {
    for (var s = 1; s <= t.seasons.length; s++) {
      for (var e = 1; e <= t.seasons[s - 1]; e++) {
        if (!isWatched(t.id, s, e)) return (s: s, e: e);
      }
    }
    return null;
  }

  // ---- actions ----
  void setDark(bool v) {
    _set(() => dark = v);
    _changed();
  }

  void setHaptics(bool v) {
    _set(() => haptics = Haptics.on = v);
    if (v) Haptics.select(); // let the person feel what they just switched on
    _changed();
  }

  /// Where suggestions come from right now.
  Region get region => resolveRegion(manual: regionManual, useLocation: useLocation, gpsCountry: gpsCountry, gpsAdmin: gpsAdmin, device: deviceCountry());

  /// Chooses a country by hand. It wins over location and the device setting.
  void setRegionManual(String country) {
    _set(() => regionManual = country.toUpperCase());
    _changed();
  }

  /// "Use device setting": forgets the hand-picked country and any stored location result.
  void useDeviceRegion() {
    _set(() {
      regionManual = null;
      useLocation = false;
      gpsCountry = gpsAdmin = null;
    });
    _changed();
  }

  /// Keeps what a successful location lookup found, and turns "Use my location" on.
  void setGpsRegion(GeoPlace place) {
    _set(() {
      useLocation = true;
      gpsCountry = place.country.toUpperCase();
      gpsAdmin = place.admin;
    });
    _changed();
  }

  /// Turns "Use my location" off and deletes the stored result.
  void clearGpsRegion() {
    _set(() {
      useLocation = false;
      gpsCountry = gpsAdmin = null;
    });
    _changed();
  }

  void setTab(int i) => _set(() {
    tab = i;
    tabEpoch++;
  });

  void openLibrary(String filter) => _set(() {
    libTab = filter;
    tab = 2;
    tabEpoch++;
  });

  void setLibTab(String v) => _set(() => libTab = v);
  void toggleLibView() => _set(() => libGrid = !libGrid);
  void cycleSort() => _set(() => libSort = const {'recent': 'title', 'title': 'rating', 'rating': 'recent'}[libSort]!);

  void _touch(String id) => touched[id] = DateTime.now().millisecondsSinceEpoch;

  /// Records when [key] (an [epKey], or a film's id) was marked watched.
  void _stamp(String key) => watchedAt[key] = DateTime.now().millisecondsSinceEpoch;

  void showToast(String msg) {
    _toastTimer?.cancel();
    _set(() => toast = msg);
    _toastTimer = Timer(const Duration(milliseconds: 1800), () => _set(() => toast = ''));
  }

  /// True when every episode of every season of [id] is watched.
  bool seriesDone(String id) {
    final t = byId(id);
    if (t.isMovie || t.seasons.isEmpty) return false;
    for (var s = 1; s <= t.seasons.length; s++) {
      for (var e = 1; e <= t.seasons[s - 1]; e++) {
        if (!isWatched(id, s, e)) return false;
      }
    }
    return true;
  }

  /// Shows the pill (and, for a whole series, the confetti) when [s] was just finished.
  bool _checkSeasonDone(String id, int s) {
    final t = byId(id);
    for (var e = 1; e <= t.seasons[s - 1]; e++) {
      if (!isWatched(id, s, e)) return false;
    }
    final series = seriesDone(id);
    _celebrateTimer?.cancel();
    celebrate = series ? 'Series complete' : 'Season $s complete';
    _celebrateTimer = Timer(Duration(milliseconds: series ? 3200 : 2300), () => _set(() => celebrate = ''));
    if (series) {
      status[id] = 'completed';
      confettiEpoch++;
      confetti = true;
      _confettiTimer?.cancel();
      _confettiTimer = Timer(const Duration(milliseconds: 3400), () => _set(() => confetti = false));
      Haptics.series();
    } else {
      Haptics.season();
    }
    return true;
  }

  /// Home card: show the success state, then advance to the next episode of [id].
  void markNext(String id) {
    final nx = nextEp(byId(id));
    if (nx == null || marking) return;
    _set(() => marking = true);
    _later(const Duration(milliseconds: 1200), () {
      watched.add(epKey(id, nx.s, nx.e));
      _stamp(epKey(id, nx.s, nx.e));
      _touch(id);
      _changed();
      marking = false;
      if (!_checkSeasonDone(id, nx.s)) Haptics.light();
    });
  }

  void toggleEp(String id, int s, int e) {
    _set(() {
      final k = epKey(id, s, e);
      if (!watched.remove(k)) {
        watched.add(k);
        _stamp(k);
        if (!_checkSeasonDone(id, s)) Haptics.light();
      } else {
        watchedAt.remove(k);
      }
      _touch(id);
    });
    _changed();
  }

  void markSeason(String id, int s) {
    _set(() {
      for (var e = 1; e <= byId(id).seasons[s - 1]; e++) {
        if (watched.add(epKey(id, s, e))) _stamp(epKey(id, s, e));
      }
      status.putIfAbsent(id, () => 'watching');
      _touch(id);
      _checkSeasonDone(id, s);
    });
    _changed();
  }

  void setStatus(String id, String v) {
    _set(() {
      if (status[id] == v) {
        status.remove(id);
      } else {
        status[id] = v;
      }
      if (remoteShows[id]?.isMovie == true) {
        status[id] == 'completed' ? _stamp(id) : watchedAt.remove(id);
      }
      _touch(id);
    });
    _changed();
  }

  void toggleWatchlist(String id) {
    final adding = status[id] != 'plan';
    _set(() {
      adding ? status[id] = 'plan' : status.remove(id);
      watchedAt.remove(id); // a film moved back to the watchlist is no longer watched
      _touch(id);
    });
    _changed();
    Haptics.light();
    showToast(adding ? 'Added to watchlist' : 'Removed from watchlist');
  }

  void setRating(String id, int n) {
    _set(() {
      ratings[id] == n ? ratings.remove(id) : ratings[id] = n;
      _touch(id);
    });
    _changed();
    Haptics.select();
  }

  void toggleReminder(String key) {
    final on = !reminders.contains(key);
    _set(() => on ? reminders.add(key) : reminders.remove(key));
    _changed();
    Haptics.light();
    showToast(on ? 'Reminder on' : 'Reminder off');
  }

  void addRecent(String r) {
    final v = r.trim();
    if (v.isEmpty) return;
    _set(() => recents = [v, ...recents.where((x) => x.toLowerCase() != v.toLowerCase())].take(8).toList());
    _changed();
  }

  void removeRecent(String r) {
    _set(() => recents = recents.where((x) => x != r).toList());
    _changed();
  }

  void clearRecents() {
    _set(() => recents = []);
    _changed();
  }
}

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
