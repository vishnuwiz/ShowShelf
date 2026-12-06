import 'package:material_ui/material_ui.dart';

import '../data.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/kit.dart';

/// The "Reviews" section of a title: user reviews from TMDB, with a skeleton while they load,
/// an empty state when there are none, and a retry when TMDB cannot be reached.
class Reviews extends StatefulWidget {
  const Reviews(this.show, {super.key});
  final Show show;

  @override
  State<Reviews> createState() => _ReviewsState();
}

class _ReviewsState extends State<Reviews> {
  late Future<List<TmdbReview>>? _future = _load();
  int _shown = 3;

  Future<List<TmdbReview>>? _load() => Tmdb.instance.enabled && widget.show.isRemote ? Tmdb.instance.reviews(widget.show) : null;

  @override
  Widget build(BuildContext context) {
    if (_future == null) return const SizedBox.shrink();
    final c = Ss.of(context);
    return FutureBuilder<List<TmdbReview>>(
      future: _future,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final list = snap.data ?? const <TmdbReview>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            H2(loading || list.isEmpty ? 'Reviews' : 'Reviews (${list.length})', top: 26),
            if (loading)
              for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 10), child: Shimmer(width: null, height: 120, radius: 18))
            else if (snap.hasError)
              px(
                Tap(
                  label: 'Could not load reviews. Try again',
                  onTap: () => setState(() => _future = _load()),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(c, 18),
                    child: Row(
                      children: [
                        Ic(I.alert, size: 20, color: c.sub),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            snap.error is TmdbException ? (snap.error as TmdbException).message : 'Could not load reviews.',
                            style: ts(13, color: c.sub, height: 1.35),
                          ),
                        ),
                        Text('Try again', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              )
            else if (list.isEmpty)
              px(
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardDeco(c, 18),
                  child: Text('No reviews yet. TMDB has none for this title.', style: ts(14, color: c.sub, height: 1.4)),
                ),
              )
            else ...[
              for (final r in list.take(_shown)) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: _ReviewCard(r)),
              if (list.length > _shown)
                px(
                  Tap(
                    label: 'Show more reviews',
                    onTap: () => setState(() => _shown += 5),
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: cardDeco(c, 16),
                      child: Text('Show more reviews', style: ts(15, w: FontWeight.w600, color: c.accentInk)),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text('Reviews are written by TMDB users and are not endorsed by ShowShelf.', style: ts(12, color: c.sub, height: 1.4)),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _ReviewCard extends StatefulWidget {
  const _ReviewCard(this.r);
  final TmdbReview r;

  @override
  State<_ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends State<_ReviewCard> {
  bool open = false;

  static const _collapsedLines = 5;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final r = widget.r;
    final style = ts(14, height: 1.5, color: c.text);
    return LayoutBuilder(
      builder: (context, box) {
        final tp = TextPainter(text: TextSpan(text: r.content, style: style), maxLines: _collapsedLines, textDirection: TextDirection.ltr)
          ..layout(maxWidth: box.maxWidth - 32);
        final long = tp.didExceedMaxLines;
        tp.dispose();
        return Container(
          padding: const EdgeInsets.all(16),
          decoration: cardDeco(c, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent),
                    child: Text(String.fromCharCode(r.author.runes.first).toUpperCase(), style: ts(15, w: FontWeight.w700, color: c.onAccent)),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w600)),
                        if (r.date != null) Text(fmtDate(r.date!), style: ts(12, color: c.sub)),
                      ],
                    ),
                  ),
                  if (r.rating != null) Semantics(label: 'Rated ${_num(r.rating!)} out of 10', child: Rating(_num(r.rating!))),
                ],
              ),
              const SizedBox(height: 10),
              Text(r.content, maxLines: open ? null : _collapsedLines, overflow: open ? TextOverflow.visible : TextOverflow.ellipsis, style: style),
              if (long)
                Tap(
                  label: open ? 'Show less' : 'Read more',
                  onTap: () => setState(() => open = !open),
                  child: SizedBox(
                    height: 40,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(open ? 'Show less' : 'Read more', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// "3 Mar 2024".
String fmtDate(DateTime d) {
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${mo[d.month - 1]} ${d.year}';
}
