import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../account.dart';
import '../data.dart';
import '../review_store.dart';
import '../shell.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'reviews.dart';

/// A review as a card for a feed or a reviewer's page: spoilers hidden, the title linked, the author linked
/// unless [openAuthor] is false (on that person's own page).
ReviewItem reviewItem(BuildContext context, UserReview r, {required String? me, bool openAuthor = true}) {
  void openThis() {
    if (remoteShows.containsKey(r.titleId)) {
      unawaited(openTitle(context, r.titleId));
    } else {
      openSearch(context, r.titleName);
    }
  }

  return ReviewItem(
    author: r.displayName.isEmpty ? '@${r.username}' : r.displayName,
    text: r.text,
    rating: r.rating?.toString(),
    ratingOf: 5,
    date: r.createdAt,
    avatar: r.avatar,
    mine: r.uid == me,
    spoiler: r.spoiler,
    title: r.titleName.isEmpty ? null : r.titleName,
    onTitle: r.titleName.isEmpty ? null : openThis,
    onAuthor: openAuthor && r.uid != me ? () => unawaited(openReviewer(context, r)) : null,
  );
}

/// Header button on Home that opens [FriendsScreen]. Hidden when signed out or when reviews are unavailable.
class FriendsButton extends StatelessWidget {
  const FriendsButton({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = AccountScope.maybeOf(context)?.user?.uid;
    if (uid == null || !ReviewStore.instance.available) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: IconBtn(I.users, label: 'Friends', onTap: () => unawaited(openFriends(context))),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title, {this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => px(
    Row(
      children: [
        IconBtn(I.back, label: 'Back', onTap: () => Navigator.of(context).maybePop()),
        const SizedBox(width: 12),
        Expanded(child: H1(title, size: 24)),
        ?trailing,
      ],
    ),
  );
}

Widget _message(BuildContext context, String text) => px(Text(text, style: ts(14, color: Ss.of(context).sub, height: 1.4)));

Widget _skeleton() => px(Column(children: [for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(bottom: 10), child: Shimmer(width: null, height: 96, radius: 18))]));

/// Follow or Following. Saves straight away and puts the label back if the save fails.
class FollowButton extends StatefulWidget {
  const FollowButton({super.key, required this.me, required this.person, required this.following, this.onChanged});
  final String me;
  final Follow person; // who to follow; `follower` is ignored
  final bool following;
  final ValueChanged<bool>? onChanged;

  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  late bool _on = widget.following;
  bool _busy = false;

  Future<void> _toggle() async {
    if (_busy) return;
    final next = !_on;
    setState(() {
      _on = next;
      _busy = true;
    });
    try {
      if (next) {
        final p = widget.person;
        await ReviewStore.instance.follow(Follow(follower: widget.me, followee: p.followee, username: p.username, displayName: p.displayName, avatar: p.avatar));
      } else {
        await ReviewStore.instance.unfollow(widget.me, widget.person.followee);
      }
      widget.onChanged?.call(next);
    } catch (_) {
      if (mounted) {
        setState(() => _on = !next);
        AppScope.of(context).showToast('Could not save that. Check your connection.');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => SsButton(label: _on ? 'Following' : 'Follow', secondary: _on, onTap: () => unawaited(_toggle()));
}

class _ReviewerData {
  const _ReviewerData(this.reviews, this.following);
  final List<UserReview> reviews;
  final bool following;
}

/// One reviewer's page: who they are, a Follow button and everything they have reviewed.
class ReviewerScreen extends StatefulWidget {
  const ReviewerScreen({super.key, required this.uid, required this.username, required this.displayName, required this.avatar});
  final String uid, username, displayName;
  final int avatar;

  @override
  State<ReviewerScreen> createState() => _ReviewerScreenState();
}

class _ReviewerScreenState extends State<ReviewerScreen> {
  Future<_ReviewerData>? _future;

  Future<_ReviewerData> _load(String? me) async {
    final reviews = await ReviewStore.instance.reviewsBy([widget.uid]);
    final following = me == null ? false : (await ReviewStore.instance.following(me)).any((f) => f.followee == widget.uid);
    return _ReviewerData(reviews, following);
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final me = AccountScope.maybeOf(context)?.user?.uid;
    _future ??= _load(me);
    final name = widget.displayName.isEmpty ? '@${widget.username}' : widget.displayName;
    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        const _Header('Reviewer'),
        const SizedBox(height: 16),
        px(
          Row(
            children: [
              ProfileAvatar(widget.avatar, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(18, w: FontWeight.w700)),
                    Text('@${widget.username}', style: ts(13, color: c.sub)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        FutureBuilder<_ReviewerData>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return _skeleton();
            if (snap.hasError) return _message(context, 'Could not load this page. Check your connection and try again.');
            final data = snap.data!;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (me != null && me != widget.uid)
                  px(
                    FollowButton(
                      me: me,
                      following: data.following,
                      person: Follow(follower: me, followee: widget.uid, username: widget.username, displayName: widget.displayName, avatar: widget.avatar),
                    ),
                  ),
                const SizedBox(height: 16),
                if (data.reviews.isEmpty)
                  _message(context, 'No reviews yet.')
                else
                  for (final r in data.reviews)
                    Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: ReviewCard(reviewItem(context, r, me: me, openAuthor: false))),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _FriendsData {
  const _FriendsData(this.following, this.reviews);
  final List<Follow> following;
  final List<UserReview> reviews;
}

/// The people you follow and the latest reviews from them.
class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key});

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  Future<_FriendsData>? _future;

  Future<_FriendsData> _load(String me) async {
    final following = await ReviewStore.instance.following(me);
    final reviews = following.isEmpty ? const <UserReview>[] : await ReviewStore.instance.reviewsBy([for (final f in following) f.followee]);
    return _FriendsData(following, reviews);
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final me = AccountScope.maybeOf(context)?.user?.uid;
    if (me != null) _future ??= _load(me);
    return ListView(
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 16, bottom: 32),
      children: [
        const _Header('Friends'),
        const SizedBox(height: 16),
        if (_future == null)
          _message(context, 'Sign in to follow people and see what they review.')
        else
          FutureBuilder<_FriendsData>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) return _skeleton();
              if (snap.hasError) return _message(context, 'Could not load your friends. Check your connection and try again.');
              final data = snap.data!;
              if (data.following.isEmpty) {
                return _message(context, 'You are not following anyone yet. Tap a reviewer\'s name on any title\'s ShowShelf reviews to follow them.');
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  px(Text('Following ${data.following.length}', style: ts(13, w: FontWeight.w600, color: c.sub))),
                  const SizedBox(height: 8),
                  for (final f in data.following)
                    Tap(
                      label: 'Open ${f.displayName.isEmpty ? f.username : f.displayName}',
                      onTap: () => unawaited(openFollowed(context, f)),
                      child: SizedBox(
                        height: 52,
                        child: px(
                          Row(
                            children: [
                              ProfileAvatar(f.avatar, size: 36),
                              const SizedBox(width: 10),
                              Expanded(child: Text(f.displayName.isEmpty ? '@${f.username}' : f.displayName, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(14, w: FontWeight.w600))),
                              Text('@${f.username}', style: ts(12, color: c.sub)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  px(Text('Latest reviews', style: ts(13, w: FontWeight.w600, color: c.sub))),
                  const SizedBox(height: 8),
                  if (data.reviews.isEmpty)
                    _message(context, 'Nothing yet. Reviews from the people you follow show up here.')
                  else
                    for (final r in data.reviews)
                      Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10), child: ReviewCard(reviewItem(context, r, me: me))),
                ],
              );
            },
          ),
      ],
    );
  }
}
