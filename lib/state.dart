import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'cloud_store.dart';
import 'data.dart';
import 'profile.dart';
import 'tmdb.dart';

/// Whole-app state for one signed-in person: their profile and their library,
/// both kept in their own Firestore document. One ChangeNotifier is enough at
/// this size. Nothing here is seeded; a new person starts empty.
class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState({this.cloud}) : restored = cloud == null;

  /// Online copy of this person's data. Null means the app runs on this device only (tests).
  final CloudStore? cloud;

  /// False until the saved profile and library have loaded. Screens show skeletons meanwhile.
  bool restored;

  /// Set when the saved data could not be read. The app must not offer to create a
  /// profile then, or it could overwrite one that exists.
  String? loadError;

  UserProfile? profile;

  bool dark = true;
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
  final Map<String, int> touched = {}; // title id -> last change, ms since epoch
  final Map<String, int> activity = {}; // 'yyyy-MM' -> minutes watched
  List<String> recents = [];

  // Home "continue watching"
  bool marking = false;

  // Overlays
  String toast = '';
  String celebrate = '';

  final List<Timer> _timers = [];
  Timer? _toastTimer, _celebrateTimer, _saveTimer;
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
    for (final t in [..._timers, _toastTimer, _celebrateTimer, _saveTimer]) {
      t?.cancel();
    }
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ---- cloud sync ----

  /// Loads the saved profile and library, then keeps the library saved.
  Future<void> restore() async {
    final c = cloud;
    if (c == null) return;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    if (loadError != null) _set(() => loadError = null);
    try {
      final saved = await c.load();
      if (_disposed) return;
      _set(() {
        if (saved != null) {
          applyCloud(saved);
          profile = UserProfile.tryParse(saved['profile']);
        }
        restored = true;
      });
    } catch (e) {
      debugPrint('ShowShelf: could not load saved data: $e');
      if (_disposed) return;
      _set(() => loadError = 'We could not load your shelf. Check your connection and try again.');
      return;
    }
    _ready = true;
    if (_dirty) _changed();
    // Release dates move; ask TMDB again about the titles this person tracks.
    final tracked = [for (final id in status.keys) ?findShow(id)];
    if (tracked.isNotEmpty) {
      unawaited(Tmdb.instance.refresh(tracked).then((_) {
        if (!_disposed) notifyListeners();
      }));
    }
  }

  /// Creates or updates the profile. Throws if it could not be saved.
  Future<void> saveProfile(UserProfile p) async {
    await cloud?.saveProfile(p.toJson());
    if (_disposed) return;
    _set(() => profile = p);
  }

  /// Call after every change worth keeping. Saves once, shortly after the
  /// last change, so a burst of taps costs a single write.
  void _changed() {
    if (cloud == null) return;
    _dirty = true;
    if (!_ready) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 1500), flush);
  }

  /// Saves right now if there is anything unsaved.
  Future<void> flush() async {
    final c = cloud;
    if (c == null || !_dirty || !_ready) return;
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

  /// The library fields stored online (the profile is stored separately).
  Map<String, dynamic> toCloud() {
    final byShow = <String, List<String>>{};
    for (final k in watched) {
      final last = k.lastIndexOf('-');
      final split = k.lastIndexOf('-', last - 1);
      byShow.putIfAbsent(k.substring(0, split), () => []).add(k.substring(split + 1));
    }
    bool kept(String id) => status.containsKey(id) || ratings.containsKey(id) || byShow.containsKey(id);
    return {
      'v': 2,
      'dark': dark,
      'status': Map<String, String>.of(status),
      'ratings': Map<String, int>.of(ratings),
      'watched': {
        for (final e in byShow.entries) e.key: (e.value..sort()),
      },
      'reminders': (reminders.toList()..sort()),
      'recents': List<String>.of(recents),
      'touched': Map<String, int>.of(touched),
      'activity': Map<String, int>.of(activity),
      // The titles themselves, so the library can be shown again without asking TMDB.
      'shows': {
        for (final t in remoteShows.values)
          if (t.detailed && kept(t.id)) t.id: t.toJson(),
      },
    };
  }

  /// Replaces local data with a document from [toCloud].
  void applyCloud(Map<String, dynamic> d) {
    Map<String, dynamic> map(Object? o) => o is Map ? Map<String, dynamic>.from(o) : <String, dynamic>{};
    List<String> list(Object? o, List<String> fallback) => o is List ? List<String>.from(o) : fallback;

    for (final e in map(d['shows']).entries) {
      try {
        remoteShows[e.key] = Show.fromJson(Map<String, dynamic>.from(e.value as Map));
      } catch (err) {
        debugPrint('ShowShelf: skipped saved title ${e.key}: $err');
      }
    }
    // Only titles that can be shown, so counts never include something invisible.
    final known = remoteShows.keys.toSet();

    dark = d['dark'] as bool? ?? dark;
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
    touched
      ..clear()
      ..addAll({for (final e in map(d['touched']).entries) if (e.value is num) e.key: (e.value as num).toInt()});
    activity
      ..clear()
      ..addAll({for (final e in map(d['activity']).entries) if (e.value is num) e.key: (e.value as num).toInt()});
    reminders
      ..clear()
      ..addAll(list(d['reminders'], const []));
    recents = list(d['recents'], recents);
  }

  // ---- derived ----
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

  /// Titles in the library (with [st] as status, if given), most recently touched first.
  List<Show> libraryShows([String? st]) {
    final out = [
      for (final e in status.entries)
        if ((st == null || e.value == st) && findShow(e.key) != null) findShow(e.key)!,
    ];
    out.sort((a, b) => (touched[b.id] ?? 0).compareTo(touched[a.id] ?? 0));
    return out;
  }

  int count(String st) => status.entries.where((e) => e.value == st && findShow(e.key) != null).length;

  /// The series to continue: the one being watched that was touched last and still has an episode left.
  Show? get continueShow {
    for (final t in libraryShows('watching')) {
      if (!t.isMovie && t.seasons.isNotEmpty && nextEp(t) != null) return t;
    }
    return null;
  }

  /// Minutes watched per 'yyyy-MM'.
  int minutesIn(String month) => activity[month] ?? 0;

  static String monthKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

  void _touch(String id) => touched[id] = DateTime.now().millisecondsSinceEpoch;

  void _bump(int minutes) {
    if (minutes == 0) return;
    final k = monthKey(DateTime.now());
    activity[k] = math.max(0, (activity[k] ?? 0) + minutes);
  }

  // ---- actions ----
  void setDark(bool v) {
    _set(() => dark = v);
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

  void showToast(String msg) {
    _toastTimer?.cancel();
    _set(() => toast = msg);
    _toastTimer = Timer(const Duration(milliseconds: 1800), () => _set(() => toast = ''));
  }

  void _checkSeasonDone(String id, int s) {
    final t = byId(id);
    for (var e = 1; e <= t.seasons[s - 1]; e++) {
      if (!isWatched(id, s, e)) return;
    }
    _celebrateTimer?.cancel();
    celebrate = 'Season $s complete';
    _celebrateTimer = Timer(const Duration(milliseconds: 2300), () => _set(() => celebrate = ''));
  }

  int _minutes(Show t, int s, int e) => Tmdb.instance.minutesOf(t, s, e) ?? 0;

  /// Home card: show the success state, then advance to the next episode.
  void markHome() {
    final t = continueShow;
    if (t == null || marking) return;
    final nx = nextEp(t)!;
    _set(() => marking = true);
    _later(const Duration(milliseconds: 1200), () {
      watched.add(epKey(t.id, nx.s, nx.e));
      _bump(_minutes(t, nx.s, nx.e));
      _touch(t.id);
      _changed();
      marking = false;
      _checkSeasonDone(t.id, nx.s);
    });
  }

  void toggleEp(String id, int s, int e) {
    _set(() {
      final k = epKey(id, s, e);
      final t = byId(id);
      if (!watched.remove(k)) {
        watched.add(k);
        _bump(_minutes(t, s, e));
        status.putIfAbsent(id, () => 'watching');
        _checkSeasonDone(id, s);
      } else {
        _bump(-_minutes(t, s, e));
      }
      _touch(id);
    });
    _changed();
  }

  void markSeason(String id, int s) {
    _set(() {
      final t = byId(id);
      for (var e = 1; e <= t.seasons[s - 1]; e++) {
        if (watched.add(epKey(id, s, e))) _bump(_minutes(t, s, e));
      }
      status.putIfAbsent(id, () => 'watching');
      _touch(id);
      _checkSeasonDone(id, s);
    });
    _changed();
  }

  void setStatus(String id, String v) {
    _set(() {
      final t = findShow(id);
      final was = status[id];
      if (was == v) {
        status.remove(id);
      } else {
        status[id] = v;
      }
      // A finished movie counts toward watch time; undoing it takes it back.
      if (t != null && t.isMovie) {
        if (status[id] == 'completed' && was != 'completed') _bump(t.run);
        if (was == 'completed' && status[id] != 'completed') _bump(-t.run);
      }
      _touch(id);
    });
    _changed();
  }

  void toggleWatchlist(String id) {
    final adding = status[id] != 'plan';
    _set(() {
      adding ? status[id] = 'plan' : status.remove(id);
      _touch(id);
    });
    _changed();
    showToast(adding ? 'Added to watchlist' : 'Removed from watchlist');
  }

  void setRating(String id, int n) {
    _set(() {
      ratings[id] == n ? ratings.remove(id) : ratings[id] = n;
      _touch(id);
    });
    _changed();
  }

  void toggleReminder(String key) {
    final on = !reminders.contains(key);
    _set(() => on ? reminders.add(key) : reminders.remove(key));
    _changed();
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
