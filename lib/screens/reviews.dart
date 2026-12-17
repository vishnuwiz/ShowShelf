import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../data.dart';
import '../jikan.dart';
import '../omdb.dart';
import '../profile.dart';
import '../review_store.dart';
import '../shell.dart';
import '../state.dart';
import '../theme.dart';
import '../tmdb.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'review_social.dart';

/// The reviews part of a title page: IMDb, Rotten Tomatoes and Metacritic scores from OMDb, then
/// reviews from ShowShelf people, TMDB users and (for anime) MyAnimeList, one source at a time.
/// Each source says why it is empty and offers a retry when it could not be reached.
class Reviews extends StatefulWidget {
  const Reviews(this.show, {super.key});
  final Show show;

  @override
  State<Reviews> createState() => _ReviewsState();
}

enum _Source { shelf, tmdb, mal }

class _ReviewsState extends State<Reviews> {
  _Source? _source;

  List<_Source> get _sources => [
    if (ReviewStore.instance.available && widget.show.isRemote) _Source.shelf,
    if (Tmdb.instance.enabled && widget.show.isRemote) _Source.tmdb,
    if (widget.show.kind == Kind.anime) _Source.mal,
  ];

  static String _name(_Source s) => switch (s) {
    _Source.shelf => 'ShowShelf',
    _Source.tmdb => 'TMDB',
    _Source.mal => 'MyAnimeList',
  };

  @override
  Widget build(BuildContext context) {
    final sources = _sources;
    final scores = _Scores(widget.show);
    if (sources.isEmpty) return scores;
    final current = sources.contains(_source) ? _source! : (sources.contains(_Source.tmdb) ? _Source.tmdb : sources.first);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        scores,
        const H2('Reviews', top: 26, bottom: 4),
        if (sources.length > 1)
          PillRow(
            children: [for (final s in sources) Pill(_name(s), padH: 14, on: s == current, onTap: () => setState(() => _source = s))],
          ),
        const SizedBox(height: 8),
        switch (current) {
          _Source.shelf => _ShelfTab(widget.show, key: ValueKey('shelf${widget.show.id}')),
          _Source.tmdb => _FeedTab(
            key: ValueKey('tmdb${widget.show.id}'),
            load: () async => [
              for (final r in await Tmdb.instance.reviews(widget.show))
                ReviewItem(author: r.author, text: r.content, rating: r.rating == null ? null : _num(r.rating!), ratingOf: 10, date: r.date),
            ],
            empty: 'No reviews yet. TMDB has none for this title.',
            note: 'Reviews are written by TMDB users and are not endorsed by ShowShelf.',
          ),
          _Source.mal => _FeedTab(
            key: ValueKey('mal${widget.show.id}'),
            load: () async => [
              for (final r in await Jikan.instance.reviews(widget.show))
                ReviewItem(author: r.author, text: r.content, rating: r.score?.toString(), ratingOf: 10, date: r.date),
            ],
            empty: 'No MyAnimeList reviews found for this title.',
            note: 'Reviews come from MyAnimeList through Jikan. Reviews marked as spoilers are left out.',
          ),
        },
      ],
    );
  }
}

String _num(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// "3 Mar 2024".
String fmtDate(DateTime d) {
  const mo = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${mo[d.month - 1]} ${d.year}';
}

// ---- Scores from OMDb ----------------------------------------------------------------------

/// IMDb, Rotten Tomatoes and Metacritic scores. Nothing at all without an OMDb key or when
/// the title has no scores, so a missing key never shows an error.
class _Scores extends StatefulWidget {
  const _Scores(this.show);
  final Show show;

  @override
  State<_Scores> createState() => _ScoresState();
}

class _ScoresState extends State<_Scores> {
  late final Future<Scores?>? _future = _load();

  Future<Scores?>? _load() {
    if (!Omdb.instance.enabled || !widget.show.isRemote) return null;
    return () async {
      final id = await Tmdb.instance.imdbId(widget.show);
      return id == null ? null : Omdb.instance.scores(id);
    }();
  }

  @override
  Widget build(BuildContext context) {
    final f = _future;
    if (f == null) return const SizedBox.shrink();
    final c = Ss.of(context);
    return FutureBuilder<Scores?>(
      future: f,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final s = snap.data;
        if (!loading && s == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const H2('Scores', top: 24, bottom: 10),
            px(
              loading
                  ? const Row(
                      children: [
                        Expanded(child: Shimmer(width: null, height: 76, radius: 16)),
                        SizedBox(width: 10),
                        Expanded(child: Shimmer(width: null, height: 76, radius: 16)),
                        SizedBox(width: 10),
                        Expanded(child: Shimmer(width: null, height: 76, radius: 16)),
                      ],
                    )
                  : IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, t) in [
                            if (s!.imdb != null) _ScoreTile('IMDb', s.imdb!.toStringAsFixed(1), '/10', s.imdb! / 10, s.imdbVotes == null ? 'IMDb rating' : '${s.imdbVotes} votes', spoken: s.imdbVotes == null ? null : '${s.imdbVotes} votes'),
                            if (s.rottenTomatoes != null) _ScoreTile('Rotten Tomatoes', '${s.rottenTomatoes}', '%', s.rottenTomatoes! / 100, 'Tomatometer'),
                            if (s.metacritic != null) _ScoreTile('Metacritic', '${s.metacritic}', '/100', s.metacritic! / 100, 'Metascore'),
                          ].indexed) ...[
                            if (i > 0) const SizedBox(width: 10),
                            Expanded(child: t),
                          ],
                        ],
                      ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text('Scores from OMDb.', style: ts(12, color: c.sub)),
            ),
          ],
        );
      },
    );
  }
}

/// One score. Every tile has the same four rows (name, value, a bar, a caption), so a row of
/// them lines up whichever scores a title has.
class _ScoreTile extends StatelessWidget {
  const _ScoreTile(this.source, this.value, this.unit, this.fraction, this.caption, {this.spoken});
  final String source, value, unit, caption;
  final double fraction; // 0 to 1, for the bar
  final String? spoken; // extra detail for screen readers

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Semantics(
      label: '$source $value${unit == '%' ? ' percent' : ' out of ${unit.substring(1)}'}${spoken == null ? '' : ', $spoken'}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: cardDeco(c, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 16,
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(source, maxLines: 1, style: ts(12, w: FontWeight.w600, color: c.sub)),
              ),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: value, style: ts(26, w: FontWeight.w700, ls: -.02, tab: true)),
                  TextSpan(text: unit, style: ts(13, w: FontWeight.w600, color: c.sub)),
                ],
              ),
              maxLines: 1,
            ),
            const SizedBox(height: 8),
            Bar(value: fraction.clamp(0.0, 1.0), height: 4, fromZero: true),
            const SizedBox(height: 8),
            Text(caption, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(11, color: c.sub)),
          ],
        ),
      ),
    );
  }
}

// ---- A list of reviews from one source -----------------------------------------------------

/// One review as it is drawn, whichever source it came from.
/// What a review card shows. [onAuthor] makes the name and picture tappable (opens that person's page);
/// [title] adds a line saying which title the review is about, and [onTitle] makes it tappable.
class ReviewItem {
  const ReviewItem({
    required this.author,
    required this.text,
    this.rating,
    this.ratingOf = 10,
    this.date,
    this.avatar,
    this.mine = false,
    this.spoiler = false,
    this.title,
    this.onAuthor,
    this.onTitle,
  });
  final String? title;
  final VoidCallback? onAuthor, onTitle;
  final String author, text;
  final bool spoiler; // the text is hidden from others until they tap to show it
  final String? rating; // already formatted
  final int ratingOf;
  final DateTime? date;
  final int? avatar; // ShowShelf profile picture; others get their initial
  final bool mine;
}

/// Loads reviews with a skeleton, an empty state and a retry, and pages them three at a time.
class _FeedTab extends StatefulWidget {
  const _FeedTab({super.key, required this.load, required this.empty, required this.note});
  final Future<List<ReviewItem>> Function() load;
  final String empty, note;

  @override
  State<_FeedTab> createState() => _FeedTabState();
}

class _FeedTabState extends State<_FeedTab> {
  late Future<List<ReviewItem>> _future = widget.load();
  int _shown = 3;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return FutureBuilder<List<ReviewItem>>(
      future: _future,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final list = snap.data ?? const <ReviewItem>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (loading)
              for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Shimmer(width: null, height: 120, radius: 18))
            else if (snap.hasError)
              _ErrorCard(snap.error, onRetry: () => setState(() {
                _future = widget.load();
              }))
            else if (list.isEmpty)
              px(
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: cardDeco(c, 18),
                  child: Text(widget.empty, style: ts(14, color: c.sub, height: 1.4)),
                ),
              )
            else ...[
              for (final r in list.take(_shown)) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: ReviewCard(r)),
              if (list.length > _shown) _MoreButton(onTap: () => setState(() => _shown += 5)),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(widget.note, style: ts(12, color: c.sub, height: 1.4)),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return px(
      Tap(
        label: 'Show more reviews',
        onTap: onTap,
        child: Container(
          height: 48,
          alignment: Alignment.center,
          decoration: cardDeco(c, 16),
          child: Text('Show more reviews', style: ts(15, w: FontWeight.w600, color: c.accentInk)),
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard(this.error, {required this.onRetry});
  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final text = switch (error) {
      TmdbException(:final message) => message,
      JikanException(:final message) => message,
      FirebaseException(code: 'permission-denied') =>
        'ShowShelf reviews are not switched on yet. The Firestore rules for reviews need to be published.',
      _ => 'Could not load reviews. Check your connection.',
    };
    return px(
      Tap(
        label: 'Could not load reviews. Try again',
        onTap: onRetry,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: cardDeco(c, 18),
          child: Row(
            children: [
              Ic(I.alert, size: 20, color: c.sub),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: ts(13, color: c.sub, height: 1.35))),
              Text('Try again', style: ts(14, w: FontWeight.w600, color: c.accentInk)),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _tapIf(VoidCallback? onTap, String label, Widget child) => onTap == null ? child : Tap(label: label, onTap: onTap, child: child);

class ReviewCard extends StatefulWidget {
  const ReviewCard(this.r, {super.key, this.actions});
  final ReviewItem r;

  /// Buttons under the text, such as Edit and Delete on your own review.
  final Widget? actions;

  @override
  State<ReviewCard> createState() => _ReviewCardState();
}

class _ReviewCardState extends State<ReviewCard> {
  bool open = false;
  bool _revealed = false;

  static const _collapsedLines = 5;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final r = widget.r;
    final style = ts(14, height: 1.5, color: c.text);
    // Your own spoiler stays readable to you; everyone else taps to show it.
    final hidden = r.spoiler && !r.mine && !_revealed;
    return LayoutBuilder(
      builder: (context, box) {
        final tp = TextPainter(text: TextSpan(text: r.text, style: style), maxLines: _collapsedLines, textDirection: TextDirection.ltr)
          ..layout(maxWidth: box.maxWidth - 28);
        final long = !hidden && tp.didExceedMaxLines;
        tp.dispose();
        return Container(
          padding: EdgeInsets.fromLTRB(14, 12, 14, widget.actions == null ? 12 : 2),
          decoration: cardDeco(c, 16, color: r.mine ? c.accent.withValues(alpha: .10) : null),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _tapIf(
                      r.onAuthor,
                      'Open ${r.author}\'s page',
                      Row(
                        children: [
                          if (r.avatar != null)
                            ProfileAvatar(r.avatar!, size: 28)
                          else
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent),
                              child: Text(String.fromCharCode(r.author.runes.first).toUpperCase(), style: ts(12, w: FontWeight.w700, color: c.onAccent)),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(flex: 3, child: Text(r.author, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w600))),
                                if (r.mine || r.date != null)
                                  Flexible(
                                    flex: 2,
                                    child: Text(' · ${[if (r.mine) 'You', if (r.date != null) fmtDate(r.date!)].join(' · ')}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(12, color: c.sub)),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (r.rating != null) Semantics(label: 'Rated ${r.rating} out of ${r.ratingOf}', child: Rating(r.rating!)),
                ],
              ),
              if (r.title != null)
                _tapIf(
                  r.onTitle,
                  'Open ${r.title}',
                  Padding(padding: const EdgeInsets.only(top: 4), child: Text('on ${r.title}', maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w600, color: c.accentInk))),
                ),
              const SizedBox(height: 6),
              if (hidden)
                Tap(
                  label: 'Contains spoilers. Show review',
                  onTap: () => setState(() => _revealed = true),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.cardEdge)),
                    child: Row(
                      children: [
                        Expanded(child: Text('Contains spoilers', style: ts(13, w: FontWeight.w600))),
                        Text('Show', style: ts(13, w: FontWeight.w600, color: c.accentInk)),
                      ],
                    ),
                  ),
                )
              else ...[
                if (r.spoiler)
                  Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('Spoilers', style: ts(12, w: FontWeight.w600, color: c.accentInk))),
                Text(r.text, maxLines: open ? null : _collapsedLines, overflow: open ? TextOverflow.visible : TextOverflow.ellipsis, style: style),
              ],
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
              ?widget.actions,
            ],
          ),
        );
      },
    );
  }
}

// ---- Reviews written in ShowShelf ----------------------------------------------------------

class _ShelfData {
  const _ShelfData(this.reviews, this.replies);
  final List<UserReview> reviews;
  final List<ReviewReply> replies;
}

/// Everyone's ShowShelf reviews of a title, with a form to write, edit or delete your own.
class _ShelfTab extends StatefulWidget {
  const _ShelfTab(this.show, {super.key});
  final Show show;

  @override
  State<_ShelfTab> createState() => _ShelfTabState();
}

class _ShelfTabState extends State<_ShelfTab> {
  late Future<_ShelfData> _future = _load();
  bool _writing = false;
  int _shown = 3;

  /// Reviews and their replies come together; a failing replies query must not hide the reviews.
  Future<_ShelfData> _load() async {
    final reviews = await ReviewStore.instance.list(widget.show.id);
    List<ReviewReply> replies;
    try {
      replies = await ReviewStore.instance.repliesFor(widget.show.id);
    } catch (_) {
      replies = const [];
    }
    return _ShelfData(reviews, replies);
  }

  void _reload() => setState(() {
    _future = _load();
  });

  Future<void> _delete(UserReview mine) async {
    final c = Ss.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.card,
        title: Text('Delete your review?', style: ts(18, w: FontWeight.w700, color: c.text)),
        content: Text('It will be removed for everyone.', style: ts(14, color: c.sub, height: 1.4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text('Cancel', style: ts(15, w: FontWeight.w600, color: c.accentInk)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text('Delete', style: ts(15, w: FontWeight.w600, color: c.sub)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ReviewStore.instance.delete(mine.titleId, mine.uid);
    } catch (_) {}
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final account = AccountScope.maybeOf(context);
    final uid = account?.user?.uid;
    final profile = account?.profile;
    final canWrite = uid != null && profile != null;
    return FutureBuilder<_ShelfData>(
      future: _future,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;
        final all = snap.data?.reviews ?? const <UserReview>[];
        final replies = snap.data?.replies ?? const <ReviewReply>[];
        List<ReviewReply> repliesTo(UserReview r) => [for (final x in replies) if (x.reviewId == r.id) x];
        final mine = [for (final r in all) if (r.uid == uid) r].firstOrNull;
        final others = [for (final r in all) if (r.uid != uid) r];
        ReviewItem item(UserReview r) => ReviewItem(
          author: r.displayName.isEmpty ? '@${r.username}' : r.displayName,
          text: r.text,
          rating: r.rating?.toString(),
          ratingOf: 5,
          date: r.createdAt,
          avatar: r.avatar,
          mine: r.uid == uid,
          spoiler: r.spoiler,
          onAuthor: r.uid == uid ? null : () => openReviewer(context, r),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (loading)
              for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.fromLTRB(20, 0, 20, 8), child: Shimmer(width: null, height: 120, radius: 18))
            else if (snap.hasError)
              _ErrorCard(snap.error, onRetry: _reload)
            else ...[
              if (canWrite && mine == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: _writing
                      ? _Composer(
                          show: widget.show,
                          uid: uid,
                          profile: profile,
                          onCancel: () => setState(() => _writing = false),
                          onSaved: () {
                            setState(() => _writing = false);
                            _reload();
                          },
                        )
                      : Tap(
                          label: 'Write a review',
                          onTap: () => setState(() => _writing = true),
                          child: Container(
                            height: 52,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(color: c.accent, borderRadius: BorderRadius.circular(16)),
                            child: Text('Write a review', style: ts(15, w: FontWeight.w600, color: c.onAccent)),
                          ),
                        ),
                ),
              if (mine != null && !_writing)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: ReviewCard(
                    item(mine),
                    actions: ReviewSocial(
                      review: mine,
                      replies: repliesTo(mine),
                      uid: uid,
                      profile: profile,
                      titleName: widget.show.title,
                      onChanged: _reload,
                      extra: [
                        Tap(
                          label: 'Edit your review',
                          onTap: () => setState(() => _writing = true),
                          child: SizedBox(height: 44, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(widthFactor: 1, child: Text('Edit', style: ts(13, w: FontWeight.w600, color: c.accentInk))))),
                        ),
                        Tap(
                          label: 'Delete your review',
                          onTap: () => unawaited(_delete(mine)),
                          child: SizedBox(height: 44, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(widthFactor: 1, child: Text('Delete', style: ts(13, w: FontWeight.w600, color: c.sub))))),
                        ),
                      ],
                    ),
                  ),
                ),
              if (mine != null && _writing)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: _Composer(
                    show: widget.show,
                    uid: uid!,
                    profile: profile!,
                    existing: mine,
                    onCancel: () => setState(() => _writing = false),
                    onSaved: () {
                      setState(() => _writing = false);
                      _reload();
                    },
                  ),
                ),
              if (others.isEmpty && mine == null)
                px(
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: cardDeco(c, 18),
                    child: Text(
                      canWrite ? 'No ShowShelf reviews yet. Be the first.' : 'No ShowShelf reviews yet.',
                      style: ts(14, color: c.sub, height: 1.4),
                    ),
                  ),
                ),
              for (final r in others.take(_shown))
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: ReviewCard(
                    item(r),
                    actions: ReviewSocial(review: r, replies: repliesTo(r), uid: uid, profile: profile, titleName: widget.show.title, onChanged: _reload),
                  ),
                ),
              if (others.length > _shown) _MoreButton(onTap: () => setState(() => _shown += 5)),
            ],
          ],
        );
      },
    );
  }
}

/// The form for writing or editing your review: optional stars and the text.
class _Composer extends StatefulWidget {
  const _Composer({required this.show, required this.uid, required this.profile, required this.onCancel, required this.onSaved, this.existing});
  final Show show;
  final String uid;
  final Profile profile;
  final UserReview? existing;
  final VoidCallback onCancel, onSaved;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  late final _text = TextEditingController(text: widget.existing?.text ?? '');
  int? _stars;
  late bool _spoiler = widget.existing?.spoiler ?? false;
  bool _busy = false;
  String? _error;

  bool _seeded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    // A rating already given on the shelf is the starting point for the stars.
    _stars = widget.existing?.rating ?? AppScope.of(context).ratings[widget.show.id];
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _post() async {
    final err = UserReview.textError(_text.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ReviewStore.instance.save(
        UserReview(
          titleId: widget.show.id,
          uid: widget.uid,
          username: widget.profile.username,
          displayName: widget.profile.displayName,
          avatar: widget.profile.avatar,
          rating: _stars,
          text: _text.text.trim(),
          spoiler: _spoiler,
          titleName: widget.show.title,
        ),
      );
      if (mounted) widget.onSaved();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not post your review. Check your connection and try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: cardDeco(c, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.existing == null ? 'Your review' : 'Edit your review', style: ts(14, w: FontWeight.w600)),
          Row(
            children: [
              for (var n = 1; n <= 5; n++)
                Tap(
                  label: 'Give $n of 5 stars',
                  selected: n <= (_stars ?? 0),
                  onTap: () => setState(() => _stars = _stars == n ? null : n),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(child: Ic(I.star, size: 24, stroke: 1.6, fill: n <= (_stars ?? 0), color: n <= (_stars ?? 0) ? c.accentInk : c.sub)),
                  ),
                ),
            ],
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: c.cardEdge)),
            child: TextField(
              controller: _text,
              minLines: 2,
              maxLines: 6,
              maxLength: UserReview.maxText,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
              onChanged: (_) => setState(() => _error = null),
              style: ts(15, color: c.text, height: 1.45),
              decoration: InputDecoration.collapsed(hintText: 'What did you think of ${widget.show.title}?', hintStyle: ts(15, color: c.sub)),
            ),
          ),
          // The count only appears when it matters: near the limit, or when something is wrong.
          if (_error != null || _text.text.runes.length > UserReview.maxText * 0.8)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _error ?? '${_text.text.runes.length} / ${UserReview.maxText}',
                style: ts(12, color: _error == null ? c.sub : c.accentInk),
              ),
            ),
          Row(
            children: [
              Expanded(child: Text('Contains spoilers', style: ts(13, color: c.text))),
              SsSwitch(on: _spoiler, label: 'Contains spoilers', onTap: () => setState(() => _spoiler = !_spoiler)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: SsButton(label: 'Cancel', secondary: true, onTap: _busy ? () {} : widget.onCancel)),
              const SizedBox(width: 10),
              Expanded(child: SsButton(label: widget.existing == null ? 'Post' : 'Save', busy: _busy, onTap: () => unawaited(_post()))),
            ],
          ),
        ],
      ),
    );
  }
}
