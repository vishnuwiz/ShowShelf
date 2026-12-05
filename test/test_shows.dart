import 'package:showshelf/data.dart';

/// A title for tests. Lives only in test code; the app ships with none.
Show testShow(String id, {Kind kind = Kind.series, String? title, List<int>? seasons, DateTime? next, String nextLabel = '', int run = 0, String genre = 'Drama', List<String> cast = const []}) {
  final t = title ?? 'Test $id';
  final tv = kind != Kind.movie;
  final show = Show(
    id: id,
    kind: kind,
    title: t,
    pt: t,
    year: 2024,
    genre: genre,
    r: 7.5,
    h: 120,
    v: 1,
    dir: '',
    syn: 'A test title.',
    run: run,
    seasons: tv ? (seasons ?? const [3, 3]) : const [],
    castNames: cast,
    nextDate: next,
    nextLabel: nextLabel,
    detailed: true,
  );
  remoteShows[id] = show;
  return show;
}
