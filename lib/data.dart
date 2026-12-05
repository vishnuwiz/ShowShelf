// Shared types and helpers. There is no built-in content: every title comes
// from TMDB (see tmdb.dart) and every library entry from the signed-in user's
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
    this.seasons = const [],
    this.fs,
    this.poster,
    this.backdrop,
    this.castNames = const [],
    this.detailed = false,
    this.epRun = 0,
  });

  final String id, title, genre, dir, syn;
  final String pt; // poster title, may contain a line break
  final Kind kind;
  final int year, run, h, v; // run in minutes; h = art hue; v = art variant 0..3
  final int epRun; // typical episode length in minutes from TMDB, 0 when unknown
  final double r; // approximate TMDB-style rating
  final List<int> seasons; // episodes per season (series/anime only)
  final double? fs; // poster title size override, fraction of poster width
  final String? poster; // optional poster image URL; the painted art is used when null or it fails to load
  final String? backdrop; // optional wide image URL
  final List<String> castNames; // top-billed cast from TMDB
  final bool detailed; // searched titles: runtime, cast and seasons have been loaded

  /// TMDB ids look like m550 (movie) and t1396 (TV).
  bool get isRemote => RegExp(r'^[mt]\d+$').hasMatch(id);

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'title': title,
    'year': year,
    'genre': genre,
    'r': r,
    'run': run,
    'dir': dir,
    'syn': syn,
    'seasons': seasons,
    'poster': poster,
    'backdrop': backdrop,
    'cast': castNames,
    'epRun': epRun,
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
      seasons: List<int>.from(j['seasons'] as List? ?? const []),
      poster: j['poster'] as String?,
      backdrop: j['backdrop'] as String?,
      detailed: true,
      epRun: (j['epRun'] as num?)?.toInt() ?? 0,
    );
  }

  bool get isMovie => kind == Kind.movie;
  int get totalEps => seasons.fold(0, (a, b) => a + b);
  String get kindLabel => switch (kind) {
    Kind.movie => 'Movie',
    Kind.anime => 'Anime',
    Kind.series => 'Series',
  };
}

String initials(String name) => name.split(' ').where((x) => x.isNotEmpty).map((x) => x[0]).take(2).join();

/// Every TMDB title seen so far, by id. Filled from TMDB at run time and
/// restored from the saved library.
final remoteShows = <String, Show>{};

Show byId(String id) => remoteShows[id]!;

enum RelType { ep, season, movie, series }

class Release {
  const Release(this.d, this.id, this.label, this.type);
  final DateTime d;
  final String id, label;
  final RelType type;
  String get key => '${isoDate(d)}$id';
  String get kindLabel => switch (type) {
    RelType.movie => 'Movie',
    RelType.season => 'New season',
    RelType.series => 'New series',
    RelType.ep => 'New episode',
  };
}

/// Today's date at midnight, local time.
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
