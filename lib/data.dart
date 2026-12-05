// Show model and date helpers. There is no built-in catalogue: every title comes
// from TMDB (see tmdb.dart) and every person's library comes from their own
// Firestore document.

enum Kind { movie, series, anime }

class Show {
  const Show({
    required this.id,
    required this.kind,
    required this.title,
    required this.pt,
    required this.year,
    required this.genre,
    required this.r,
    required this.h,
    required this.v,
    required this.dir,
    required this.syn,
    this.run = 0,
    this.epRun = 0,
    this.seasons = const [],
    this.fs,
    this.poster,
    this.backdrop,
    this.castNames = const [],
    this.similar = const [],
    this.nextDate,
    this.nextLabel = '',
    this.detailed = false,
  });

  final String id, title, genre, dir, syn;
  final String pt; // poster title, shown on the painted art while the image loads
  final Kind kind;
  final int year, run, epRun, h, v; // run and epRun in minutes; h = art hue; v = art variant 0..3
  final double r; // TMDB vote average
  final List<int> seasons; // episodes per season (series/anime only)
  final double? fs; // poster title size override, fraction of poster width
  final String? poster, backdrop; // image URLs
  final List<String> castNames;
  final List<Show> similar; // not saved; filled when details load
  final DateTime? nextDate; // next episode air date, or a movie's release date if still ahead
  final String nextLabel; // e.g. 'Season 2 · Episode 4'
  final bool detailed; // runtime, cast and seasons have been loaded

  /// True for titles from TMDB (ids like m550 and t1396).
  bool get isRemote => RegExp(r'^[mt]\d+$').hasMatch(id);

  bool get isMovie => kind == Kind.movie;
  int get totalEps => seasons.fold(0, (a, b) => a + b);
  String get kindLabel => switch (kind) {
    Kind.movie => 'Movie',
    Kind.anime => 'Anime',
    Kind.series => 'Series',
  };

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'year': year,
    'genre': genre,
    'r': r,
    'run': run,
    'epRun': epRun,
    'dir': dir,
    'syn': syn,
    'seasons': seasons,
    'poster': poster,
    'backdrop': backdrop,
    'cast': castNames,
    'next': nextDate == null ? null : isoDate(nextDate!),
    'nextLabel': nextLabel,
  };

  factory Show.fromJson(Map<String, dynamic> j) {
    final id = j['id'] as String;
    final n = int.tryParse(id.substring(1)) ?? id.hashCode.abs();
    final title = j['title'] as String;
    return Show(
      id: id,
      kind: Kind.values.firstWhere((k) => k.name == j['kind'], orElse: () => Kind.movie),
      title: title,
      pt: title,
      year: (j['year'] as num?)?.toInt() ?? 0,
      genre: j['genre'] as String? ?? '',
      r: (j['r'] as num?)?.toDouble() ?? 0,
      h: (n * 37) % 360,
      v: n % 4,
      castNames: List<String>.from(j['cast'] as List? ?? const []),
      dir: j['dir'] as String? ?? '',
      syn: j['syn'] as String? ?? '',
      run: (j['run'] as num?)?.toInt() ?? 0,
      epRun: (j['epRun'] as num?)?.toInt() ?? 0,
      seasons: List<int>.from(j['seasons'] as List? ?? const []),
      poster: j['poster'] as String?,
      backdrop: j['backdrop'] as String?,
      nextDate: j['next'] is String ? DateTime.tryParse(j['next'] as String) : null,
      nextLabel: j['nextLabel'] as String? ?? '',
      detailed: true,
    );
  }
}

String initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  return parts.take(2).map((x) => String.fromCharCode(x.runes.first).toUpperCase()).join();
}

/// Titles seen through search, browsing or the saved library, by id (m550, t1396).
/// Filled at run time from TMDB and from the person's saved library.
final remoteShows = <String, Show>{};

/// Every title the app has loaded so far.
Iterable<Show> get catalogue => remoteShows.values;

/// The title with this id. Throws if it was never loaded.
Show byId(String id) => remoteShows[id] ?? (throw StateError('Unknown title $id'));

/// The title with this id, or null if it is not loaded.
Show? findShow(String id) => remoteShows[id];

enum RelType { ep, season, movie }

/// One dated release of a title the person is tracking.
class Release {
  const Release(this.d, this.id, this.label, this.type);
  final DateTime d;
  final String id, label;
  final RelType type;
  String get key => '${isoDate(d)}$id';
  String get kindLabel => switch (type) {
    RelType.movie => 'Movie',
    RelType.season => 'New season',
    RelType.ep => 'New episode',
  };
}

/// Upcoming releases of [shows], oldest first. Only titles TMDB has a date for.
List<Release> releasesOf(Iterable<Show> shows) {
  final out = <Release>[];
  for (final t in shows) {
    final d = t.nextDate;
    if (d == null) continue;
    final type = t.isMovie ? RelType.movie : (t.nextLabel.endsWith('Episode 1') ? RelType.season : RelType.ep);
    out.add(Release(DateTime(d.year, d.month, d.day), t.id, t.nextLabel.isEmpty ? (t.isMovie ? 'In cinemas' : 'New episode') : t.nextLabel, type));
  }
  out.sort((a, b) => a.d.compareTo(b.d));
  return out;
}

/// Today, without the time of day.
DateTime get today {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

String isoDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String fmtDay(DateTime d) => '${_wd[d.weekday - 1]} ${d.day} ${_mo[d.month - 1]}';

String epKey(String id, int s, int e) => '$id-$s-$e';

const statusLabel = {'watching': 'Watching', 'completed': 'Completed', 'plan': 'Plan to watch', 'onhold': 'On hold', 'dropped': 'Dropped'};
