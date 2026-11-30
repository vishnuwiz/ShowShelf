// Catalogue of real movies, series and anime. Titles, years, runtimes, cast and
// creators are real facts; ratings are approximate TMDB-style averages and the
// synopses are written for ShowShelf. Posters are painted in code by default;
// set [Show.poster] to an image URL (for example from TMDB) to show real artwork.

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
    required this.cast,
    required this.dir,
    required this.syn,
    this.run = 0,
    this.seasons = const [],
    this.fs,
    this.poster,
    this.backdrop,
    this.castNames = const [],
    this.detailed = false,
  });

  final String id, title, genre, dir, syn;
  final String pt; // poster title, may contain a line break
  final Kind kind;
  final int year, run, h, v; // run in minutes; h = art hue; v = art variant 0..3
  final double r; // approximate TMDB-style rating
  final List<String> cast;
  final List<int> seasons; // episodes per season (series/anime only)
  final double? fs; // poster title size override, fraction of poster width
  final String? poster; // optional poster image URL; the painted art is used when null or it fails to load
  final String? backdrop; // optional wide image URL
  final List<String> castNames; // real titles from search list actor names directly; the built-in ones use [cast] ids
  final bool detailed; // searched titles: runtime, cast and seasons have been loaded

  /// True for titles found through search (ids like m550 and t1396), not the built-in catalogue.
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
      cast: const [],
      castNames: List<String>.from(j['cast'] as List? ?? const []),
      dir: j['dir'] as String? ?? '',
      syn: j['syn'] as String? ?? '',
      run: (j['run'] as num?)?.toInt() ?? 0,
      seasons: List<int>.from(j['seasons'] as List? ?? const []),
      poster: j['poster'] as String?,
      backdrop: j['backdrop'] as String?,
      detailed: true,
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

/// Cast members by id.
const people = {
  'song': 'Song Kang-ho',
  'lee': 'Lee Sun-kyun',
  'cho': 'Cho Yeo-jeong',
  'gosling': 'Ryan Gosling',
  'ford': 'Harrison Ford',
  'ana': 'Ana de Armas',
  'timothee': 'Timothée Chalamet',
  'zendaya': 'Zendaya',
  'rebecca': 'Rebecca Ferguson',
  'matthew': 'Matthew McConaughey',
  'anne': 'Anne Hathaway',
  'jessica': 'Jessica Chastain',
  'craig': 'Daniel Craig',
  'chris': 'Chris Evans',
  'frances': 'Frances McDormand',
  'strath': 'David Strathairn',
  'linda': 'Linda May',
  'adam': 'Adam Scott',
  'britt': 'Britt Lower',
  'tramell': 'Tramell Tillman',
  'phoebe': 'Phoebe Waller-Bridge',
  'sian': 'Sian Clifford',
  'olivia': 'Olivia Colman',
  'jonathan': 'Jonathan Groff',
  'holt': 'Holt McCallany',
  'anna': 'Anna Torv',
  'takuya': 'Takuya Eguchi',
  'atsumi': 'Atsumi Tanezaki',
  'saori': 'Saori Hayami',
  'kenichiro': 'Kenichiro Tsuda',
  'aoi': 'Aoi Yuki',
  'kana': 'Kana Ichinose',
  'chiaki': 'Chiaki Kobayashi',
  'tom': 'Tom Hardy',
  'charlize': 'Charlize Theron',
  'nicholas': 'Nicholas Hoult',
  'amy': 'Amy Adams',
  'jeremy': 'Jeremy Renner',
  'forest': 'Forest Whitaker',
  'daniel': 'Daniel Kaluuya',
  'allison': 'Allison Williams',
  'catherine': 'Catherine Keener',
  'michelle': 'Michelle Yeoh',
  'ke': 'Ke Huy Quan',
  'stephanie': 'Stephanie Hsu',
  'jeremyw': 'Jeremy Allen White',
  'ayo': 'Ayo Edebiri',
  'ebon': 'Ebon Moss-Bachrach',
};

String initials(String name) => name.split(' ').map((x) => x[0]).join();

const titles = <Show>[
  Show(
    id: 'parasite',
    kind: Kind.movie,
    title: 'Parasite',
    pt: 'PARASITE',
    year: 2019,
    run: 132,
    genre: 'Thriller',
    r: 8.5,
    h: 150,
    v: 0,
    cast: ['song', 'lee', 'cho'],
    dir: 'Bong Joon-ho',
    syn: 'A struggling family schemes its way into the home of a wealthy one, until a secret hidden in the house upends everyone’s plans.',
  ),
  Show(
    id: 'blade',
    kind: Kind.movie,
    title: 'Blade Runner 2049',
    pt: 'BLADE\nRUNNER\n2049',
    year: 2017,
    run: 164,
    genre: 'Sci-Fi',
    r: 7.6,
    h: 20,
    v: 1,
    cast: ['gosling', 'ford', 'ana'],
    dir: 'Denis Villeneuve',
    syn: 'A young blade runner uncovers a long-buried secret that sends him looking for a missing former blade runner.',
  ),
  Show(
    id: 'dune2',
    kind: Kind.movie,
    title: 'Dune: Part Two',
    pt: 'Dune\nPart Two',
    year: 2024,
    run: 166,
    genre: 'Sci-Fi',
    r: 8.2,
    h: 30,
    v: 3,
    cast: ['timothee', 'zendaya', 'rebecca'],
    dir: 'Denis Villeneuve',
    syn: 'Paul Atreides joins the Fremen on Arrakis and seeks revenge on those who destroyed his family, while fearing the future he sees.',
  ),
  Show(
    id: 'interstellar',
    kind: Kind.movie,
    title: 'Interstellar',
    pt: 'INTER\nSTELLAR',
    year: 2014,
    run: 169,
    genre: 'Sci-Fi',
    r: 8.4,
    h: 225,
    v: 1,
    cast: ['matthew', 'anne', 'jessica'],
    dir: 'Christopher Nolan',
    syn: 'With Earth failing, a former pilot joins an expedition through a wormhole to find humanity a new home.',
  ),
  Show(
    id: 'knives',
    kind: Kind.movie,
    title: 'Knives Out',
    pt: 'KNIVES\nOUT',
    year: 2019,
    run: 130,
    genre: 'Mystery',
    r: 7.9,
    h: 350,
    v: 0,
    cast: ['craig', 'ana', 'chris'],
    dir: 'Rian Johnson',
    syn: 'A detective investigates the death of a wealthy crime novelist whose whole family had a reason to want him gone.',
  ),
  Show(
    id: 'nomadland',
    kind: Kind.movie,
    title: 'Nomadland',
    pt: 'Nomad\nland',
    year: 2020,
    run: 108,
    genre: 'Drama',
    r: 7.3,
    h: 40,
    v: 2,
    cast: ['frances', 'strath', 'linda'],
    dir: 'Chloé Zhao',
    syn: 'After losing her job and her town, a woman in her sixties travels the American West in a van, taking seasonal work.',
  ),
  Show(
    id: 'madmax',
    kind: Kind.movie,
    title: 'Mad Max: Fury Road',
    pt: 'MAD MAX\nFURY ROAD',
    year: 2015,
    run: 120,
    genre: 'Action',
    r: 7.6,
    h: 25,
    v: 0,
    cast: ['tom', 'charlize', 'nicholas'],
    dir: 'George Miller',
    syn: 'In a desert wasteland, Max is pulled into a desperate escape led by the warrior Furiosa.',
  ),
  Show(
    id: 'arrival',
    kind: Kind.movie,
    title: 'Arrival',
    pt: 'Arrival',
    year: 2016,
    run: 116,
    genre: 'Sci-Fi',
    r: 7.6,
    h: 260,
    v: 3,
    cast: ['amy', 'jeremy', 'forest'],
    dir: 'Denis Villeneuve',
    syn: 'A linguist is recruited to communicate with alien visitors and learn why they have come to Earth.',
  ),
  Show(
    id: 'getout',
    kind: Kind.movie,
    title: 'Get Out',
    pt: 'GET\nOUT',
    year: 2017,
    run: 104,
    genre: 'Horror',
    r: 7.6,
    h: 0,
    v: 1,
    cast: ['daniel', 'allison', 'catherine'],
    dir: 'Jordan Peele',
    syn: 'A young photographer visits his girlfriend’s family estate and slowly realises something is deeply wrong.',
  ),
  Show(
    id: 'eeaao',
    kind: Kind.movie,
    title: 'Everything Everywhere All at Once',
    pt: 'Everything\nEverywhere',
    fs: 0.12,
    year: 2022,
    run: 139,
    genre: 'Sci-Fi',
    r: 7.8,
    h: 290,
    v: 2,
    cast: ['michelle', 'ke', 'stephanie'],
    dir: 'Daniel Kwan & Daniel Scheinert',
    syn: 'An overwhelmed laundromat owner is pulled into a multiverse battle where she may be the only one who can save everything.',
  ),
  Show(
    id: 'severance',
    kind: Kind.series,
    title: 'Severance',
    pt: 'SEVER\nANCE',
    year: 2022,
    seasons: [9, 10],
    genre: 'Sci-Fi',
    r: 8.3,
    h: 190,
    v: 1,
    cast: ['adam', 'britt', 'tramell'],
    dir: 'Dan Erickson',
    syn: 'Employees at a strange company have their work and personal memories surgically divided, until one begins to question what the work is for.',
  ),
  Show(
    id: 'fleabag',
    kind: Kind.series,
    title: 'Fleabag',
    pt: 'Flea\nbag',
    year: 2016,
    seasons: [6, 6],
    genre: 'Comedy',
    r: 8.1,
    h: 330,
    v: 2,
    cast: ['phoebe', 'sian', 'olivia'],
    dir: 'Phoebe Waller-Bridge',
    syn: 'A sharp-tongued, grieving woman in London navigates family, love and guilt while talking straight to the audience.',
  ),
  Show(
    id: 'mindhunter',
    kind: Kind.series,
    title: 'Mindhunter',
    pt: 'MIND\nHUNTER',
    year: 2017,
    seasons: [10, 9],
    genre: 'Crime',
    r: 8.1,
    h: 10,
    v: 1,
    cast: ['jonathan', 'holt', 'anna'],
    dir: 'Joe Penhall',
    syn: 'Two FBI agents in the late 1970s interview imprisoned serial killers to understand how they think.',
  ),
  Show(
    id: 'thebear',
    kind: Kind.series,
    title: 'The Bear',
    pt: 'THE\nBEAR',
    year: 2022,
    seasons: [8, 10, 10],
    genre: 'Drama',
    r: 8.0,
    h: 15,
    v: 0,
    cast: ['jeremyw', 'ayo', 'ebon'],
    dir: 'Christopher Storer',
    syn: 'A fine-dining chef returns to Chicago to run his late brother’s struggling sandwich shop.',
  ),
  Show(
    id: 'spyxfamily',
    kind: Kind.anime,
    title: 'Spy x Family',
    pt: 'SPY x\nFAMILY',
    year: 2022,
    seasons: [25, 12],
    genre: 'Comedy',
    r: 8.6,
    h: 345,
    v: 0,
    cast: ['takuya', 'atsumi', 'saori'],
    dir: 'Wit Studio & CloverWorks',
    syn: 'A spy, an assassin and a telepathic girl hide their true identities to pose as an ordinary family.',
  ),
  Show(
    id: 'edgerunners',
    kind: Kind.anime,
    title: 'Cyberpunk: Edgerunners',
    pt: 'Edge\nrunners',
    year: 2022,
    seasons: [10],
    genre: 'Sci-Fi',
    r: 8.6,
    h: 175,
    v: 3,
    cast: ['kenichiro', 'aoi'],
    dir: 'Studio Trigger',
    syn: 'A street kid in Night City joins a crew of mercenaries called edgerunners after losing everything.',
  ),
  Show(
    id: 'frieren',
    kind: Kind.anime,
    title: 'Frieren: Beyond Journey’s End',
    pt: 'Frieren',
    year: 2023,
    seasons: [28],
    genre: 'Fantasy',
    r: 8.9,
    h: 120,
    v: 2,
    cast: ['atsumi', 'kana', 'chiaki'],
    dir: 'Madhouse',
    syn: 'After the Demon King falls, a long-lived elf mage sets out to understand the human companions she barely knew.',
  ),
];

/// Titles found through search (see tmdb.dart), by id. Filled at run time and
/// restored from the saved library.
final remoteShows = <String, Show>{};

/// The built-in catalogue plus every searched title seen so far.
Iterable<Show> get catalogue => [...titles, ...remoteShows.values];

Show byId(String id) => remoteShows[id] ?? titles.firstWhere((t) => t.id == id);

enum RelType { ep, season, movie }

class Release {
  const Release(this.d, this.id, this.label, this.time, this.type);
  final DateTime d;
  final String id, label, time;
  final RelType type;
  String get key => '${isoDate(d)}$id';
  String get kindLabel => switch (type) {
    RelType.movie => 'Movie',
    RelType.season => 'New season',
    RelType.ep => 'New episode',
  };
}

/// Sample release schedule for the demo calendar. These dates are placeholders, not
/// real air dates; replace them with a real source (for example TMDB) before shipping.
final releases = <Release>[
  Release(DateTime(2026, 11, 21), 'spyxfamily', 'Season 2 · Episode 3', '8:30 PM', RelType.ep),
  Release(DateTime(2026, 11, 22), 'fleabag', 'Season 2 · Episode 4', '9:00 PM', RelType.ep),
  Release(DateTime(2026, 11, 23), 'frieren', 'Season 1 · Episode 7', '11:00 PM', RelType.ep),
  Release(DateTime(2026, 11, 23), 'severance', 'Season 2 · Episode 5', '6:00 PM', RelType.ep),
  Release(DateTime(2026, 11, 26), 'thebear', 'Season 3 · Episode 6', '7:00 PM', RelType.ep),
  Release(DateTime(2026, 11, 28), 'spyxfamily', 'Season 2 · Episode 4', '8:30 PM', RelType.ep),
  Release(DateTime(2026, 12, 3), 'severance', 'Season 2 · Episode 6', '9:00 PM', RelType.ep),
  Release(DateTime(2026, 12, 6), 'fleabag', 'Season 2 · Episode 5', '9:00 PM', RelType.ep),
];

/// The demo is pinned to this date so releases and "today" line up.
final today = DateTime(2026, 11, 20);

String isoDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

const monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
const _wd = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
String fmtDay(DateTime d) => '${_wd[d.weekday - 1]} ${d.day} ${_mo[d.month - 1]}';

String epTitle(Show t, int s, int e) {
  if (t.id == 'severance') {
    const l = [
      ['Good News About Hell', 'Half Loop', 'In Perpetuo', 'The You You Are', 'The Grim Barbarity of Optics and Design', 'Hide and Seek', 'Defiant Jazz', 'What’s for Dinner?', 'The We We Are'],
      ['Hello, Ms. Cobel', 'Goodbye, Mrs. Selvig', 'Who Is Alive?', 'Woe’s Hollow', 'Trojan’s Horse', 'Attila', 'Chikhai Bardo', 'Sweet Vitriol', 'The After Hours', 'Cold Harbor'],
    ];
    return l[s - 1][e - 1];
  }
  // Other shows keep plain numbering rather than invented episode names.
  return 'Episode $e';
}

int epMin(Show t, int s, int e) => (t.kind == Kind.anime ? 22 : 38) + ((s * 7 + e * 5) % 9);

String epKey(String id, int s, int e) => '$id-$s-$e';

Set<String> seedWatched() => {
  for (var e = 1; e <= 9; e++) epKey('severance', 1, e),
  for (var e = 1; e <= 3; e++) epKey('severance', 2, e),
  for (var s = 1; s <= 2; s++)
    for (var e = 1; e <= 6; e++) epKey('fleabag', s, e),
  for (var e = 1; e <= 5; e++) epKey('spyxfamily', 1, e),
};

const seedStatus = {
  'parasite': 'plan',
  'blade': 'completed',
  'dune2': 'plan',
  'interstellar': 'completed',
  'knives': 'onhold',
  'nomadland': 'completed',
  'severance': 'watching',
  'fleabag': 'watching',
  'mindhunter': 'dropped',
  'spyxfamily': 'watching',
  'edgerunners': 'plan',
  'frieren': 'plan',
};

const statusLabel = {'watching': 'Watching', 'completed': 'Completed', 'plan': 'Plan to watch', 'onhold': 'On hold', 'dropped': 'Dropped'};
