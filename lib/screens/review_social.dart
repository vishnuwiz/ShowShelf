import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../profile.dart';
import '../review_store.dart';
import '../theme.dart';
import '../ui/avatars.dart';
import '../ui/kit.dart';
import 'reviews.dart' show fmtDate;

/// Like and dislike for a review or a reply. Shows both counts, highlights your own reaction and
/// updates straight away, taking it back if the save fails. Without [uid] (not signed in) it only shows the counts.
class ReactionBar extends StatefulWidget {
  const ReactionBar({super.key, required this.votes, required this.uid, required this.onVote, this.label = 'review', this.dense = false});
  final Map<String, int> votes;

  /// Smaller icons and text, for replies. The tap targets stay 44px high.
  final bool dense;
  final String? uid;

  /// Saves the reaction: 1 like, -1 dislike, 0 taken back.
  final Future<void> Function(int value) onVote;

  /// What is being reacted to, for screen readers: "review" or "reply".
  final String label;

  @override
  State<ReactionBar> createState() => _ReactionBarState();
}

class _ReactionBarState extends State<ReactionBar> {
  late Map<String, int> _votes = {...widget.votes};
  bool _failed = false;

  @override
  void didUpdateWidget(ReactionBar old) {
    super.didUpdateWidget(old);
    if (old.votes != widget.votes) _votes = {...widget.votes};
  }

  int get _mine => _votes[widget.uid] ?? 0;

  Future<void> _tap(int value) async {
    final uid = widget.uid;
    if (uid == null) return;
    final before = {..._votes};
    final next = _mine == value ? 0 : value; // tapping your own reaction again takes it back
    setState(() {
      _failed = false;
      if (next == 0) {
        _votes.remove(uid);
      } else {
        _votes[uid] = next;
      }
    });
    try {
      await widget.onVote(next);
    } catch (_) {
      if (mounted) {
        setState(() {
          _votes = before;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    Widget button(String icon, int value, int count, String name) {
      final on = _mine == value;
      final color = on ? c.accentInk : c.sub;
      return Tap(
        label: '$name this ${widget.label}, $count',
        selected: on,
        onTap: widget.uid == null ? null : () => unawaited(_tap(value)),
        child: SizedBox(
          height: 44,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Ic(icon, size: widget.dense ? 16 : 18, color: color, fill: on),
                const SizedBox(width: 4),
                Text('$count', style: ts(widget.dense ? 12 : 13, w: FontWeight.w600, color: color, tab: true)),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button(I.thumbUp, 1, _votes.likes, 'Like'),
        button(I.thumbDown, -1, _votes.dislikes, 'Dislike'),
        if (_failed) Text('Could not save', style: ts(12, color: c.sub)),
      ],
    );
  }
}

/// Tells the author their review or reply was liked or replied to. Never blocks or fails what the person was doing:
/// a refused or offline write just means no notification.
Future<void> _notify({
  required String kind,
  required String targetType,
  required String targetId,
  required String to,
  required String from,
  required Profile profile,
  required String titleId,
  required String titleName,
  String snippet = '',
}) async {
  if (to == from) return;
  try {
    await ReviewStore.instance.notify(
      ActivityItem(
        to: to,
        from: from,
        kind: kind,
        targetType: targetType,
        targetId: targetId,
        titleId: titleId,
        titleName: titleName,
        username: profile.username,
        displayName: profile.displayName,
        avatar: profile.avatar,
        snippet: snippet.length > 120 ? snippet.substring(0, 120) : snippet,
      ),
    );
  } catch (_) {}
}

/// What sits under a ShowShelf review: like and dislike, Reply, the replies themselves and a box to write one.
/// [replies] are the replies to this review only. [onChanged] reloads the list after a reply is added or removed.
class ReviewSocial extends StatefulWidget {
  const ReviewSocial({super.key, required this.review, required this.replies, required this.uid, required this.profile, required this.titleName, required this.onChanged, this.extra = const []});
  final UserReview review;
  final List<ReviewReply> replies;
  final String? uid;
  final Profile? profile;

  /// The title being reviewed, shown in the other person's notification.
  final String titleName;
  final VoidCallback onChanged;

  /// More buttons on the same row, such as Edit and Delete on your own review.
  final List<Widget> extra;

  @override
  State<ReviewSocial> createState() => _ReviewSocialState();
}

class _ReviewSocialState extends State<ReviewSocial> {
  bool _open = false, _writing = false;
  ReviewReply? _replyTo; // the reply being answered, when it is not the review itself
  final _text = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  bool get _canReply => widget.uid != null && widget.profile != null;

  void _startReply([ReviewReply? to]) {
    final mention = to == null ? null : '@${to.username}';
    setState(() {
      _open = true;
      _writing = true;
      _replyTo = to;
      _error = null;
      if (mention != null && !_text.text.startsWith(mention)) _text.text = '$mention ${_text.text}';
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    });
  }

  Future<void> _post() async {
    final err = ReviewReply.textError(_text.text);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final uid = widget.uid, profile = widget.profile;
    if (uid == null || profile == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final replyTo = _replyTo;
    try {
      await ReviewStore.instance.addReply(
        ReviewReply(
          reviewId: widget.review.id,
          titleId: widget.review.titleId,
          uid: uid,
          username: profile.username,
          displayName: profile.displayName,
          avatar: profile.avatar,
          text: _text.text.trim(),
        ),
      );
      final text = _text.text.trim();
      final review = widget.review;
      unawaited(_notify(kind: 'reply', targetType: 'review', targetId: review.id, to: review.uid, from: uid, profile: profile, titleId: review.titleId, titleName: widget.titleName, snippet: text));
      if (replyTo != null && replyTo.uid != review.uid) {
        unawaited(_notify(kind: 'reply', targetType: 'reply', targetId: replyTo.id, to: replyTo.uid, from: uid, profile: profile, titleId: review.titleId, titleName: widget.titleName, snippet: text));
      }
      if (!mounted) return;
      setState(() {
        _busy = false;
        _writing = false;
        _text.clear();
      });
      widget.onChanged();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not post your reply. Check your connection and try again.';
        });
      }
    }
  }

  Future<void> _delete(ReviewReply r) async {
    try {
      await ReviewStore.instance.deleteReply(r.id);
    } catch (_) {}
    if (mounted) widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final r = widget.review;
    final n = widget.replies.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Transform.translate(
          offset: const Offset(-8, 0), // the buttons carry 8px of padding; line their icons up with the text above
          child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ReactionBar(
              votes: r.votes,
              uid: widget.uid,
              onVote: (v) async {
                await ReviewStore.instance.vote(r, widget.uid!, v);
                final profile = widget.profile;
                if (v == 1 && profile != null) {
                  unawaited(_notify(kind: 'like', targetType: 'review', targetId: r.id, to: r.uid, from: widget.uid!, profile: profile, titleId: r.titleId, titleName: widget.titleName, snippet: r.text));
                }
              },
            ),
            if (_canReply)
              Tap(
                label: 'Reply to ${r.displayName.isEmpty ? '@${r.username}' : r.displayName}',
                onTap: _startReply,
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Ic(I.reply, size: 18, color: c.sub),
                        const SizedBox(width: 4),
                        Text('Reply', style: ts(13, w: FontWeight.w600, color: c.sub)),
                      ],
                    ),
                  ),
                ),
              ),
            if (n > 0)
              Tap(
                label: _open ? 'Hide $n ${n == 1 ? 'reply' : 'replies'}' : 'Show $n ${n == 1 ? 'reply' : 'replies'}',
                onTap: () => setState(() => _open = !_open),
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_open ? 'Hide replies' : '$n ${n == 1 ? 'reply' : 'replies'}', style: ts(13, w: FontWeight.w600, color: c.accentInk)),
                        const SizedBox(width: 2),
                        RotatedBox(quarterTurns: _open ? 3 : 1, child: Ic(I.chevR, size: 16, color: c.accentInk)),
                      ],
                    ),
                  ),
                ),
              ),
            ...widget.extra,
          ],
        ),
        ),
        if (_open && n > 0)
          Container(
            margin: const EdgeInsets.only(top: 2),
            padding: const EdgeInsets.only(left: 10),
            decoration: BoxDecoration(border: Border(left: BorderSide(color: c.line, width: 2))),
            child: Column(
              children: [
                for (final reply in widget.replies)
                  _ReplyTile(
                    reply,
                    uid: widget.uid,
                    canDelete: reply.uid == widget.uid || r.uid == widget.uid, // your own, or any reply on your review
                    onReply: _canReply ? () => _startReply(reply) : null,
                    onLiked: widget.profile == null
                        ? null
                        : () => _notify(kind: 'like', targetType: 'reply', targetId: reply.id, to: reply.uid, from: widget.uid!, profile: widget.profile!, titleId: reply.titleId, titleName: widget.titleName, snippet: reply.text),
                    onDelete: () => unawaited(_delete(reply)),
                  ),
              ],
            ),
          ),
        if (_writing)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        alignment: Alignment.centerLeft,
                        decoration: BoxDecoration(color: c.bg, borderRadius: BorderRadius.circular(22), border: Border.all(color: c.cardEdge)),
                        child: TextField(
                          controller: _text,
                          autofocus: true,
                          minLines: 1,
                          maxLines: 4,
                          maxLength: ReviewReply.maxText,
                          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
                          onChanged: (_) => setState(() => _error = null),
                          style: ts(14, color: c.text, height: 1.4),
                          decoration: InputDecoration.collapsed(hintText: _replyTo == null ? 'Reply to ${r.displayName.isEmpty ? '@${r.username}' : r.displayName}' : 'Write a reply', hintStyle: ts(14, color: c.sub)),
                        ),
                      ),
                    ),
                    IconBtn(I.x, label: 'Cancel reply', plain: true, onTap: _busy ? () {} : () => setState(() => _writing = false)),
                    _SendButton(busy: _busy, onTap: () => unawaited(_post())),
                  ],
                ),
                // The count only appears when it matters: near the limit, or when something is wrong.
                if (_error != null || _text.text.runes.length > ReviewReply.maxText * 0.8)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 2),
                    child: Text(_error ?? '${_text.text.runes.length} / ${ReviewReply.maxText}', style: ts(12, color: _error == null ? c.sub : c.accentInk)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The round send button next to the reply box. Named 'Post reply' for screen readers.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.busy, required this.onTap});
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    return Tap(
      label: 'Post reply',
      onTap: busy ? () {} : onTap,
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        child: Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(shape: BoxShape.circle, color: c.accent),
          child: busy ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: c.onAccent)) : Ic(I.send, size: 18, color: c.onAccent),
        ),
      ),
    );
  }
}

class _ReplyTile extends StatelessWidget {
  const _ReplyTile(this.reply, {required this.uid, required this.canDelete, required this.onReply, required this.onDelete, this.onLiked});
  final ReviewReply reply;
  final String? uid;
  final bool canDelete;
  final VoidCallback? onReply;
  final VoidCallback onDelete;
  final Future<void> Function()? onLiked;

  @override
  Widget build(BuildContext context) {
    final c = Ss.of(context);
    final name = reply.displayName.isEmpty ? '@${reply.username}' : reply.displayName;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProfileAvatar(reply.avatar, size: 20),
              const SizedBox(width: 6),
              Flexible(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: ts(13, w: FontWeight.w600))),
              if (reply.createdAt != null) Text(' · ${fmtDate(reply.createdAt!)}', style: ts(12, color: c.sub)),
            ],
          ),
          const SizedBox(height: 3),
          Text(reply.text, style: ts(13, height: 1.4, color: c.text)),
          Transform.translate(
            offset: const Offset(-8, 0),
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ReactionBar(votes: reply.votes, uid: uid, label: 'reply', dense: true, onVote: (v) async {
                    await ReviewStore.instance.voteReply(reply, uid!, v);
                    if (v == 1) unawaited(onLiked?.call() ?? Future<void>.value());
                  }),
                if (onReply != null)
                  Tap(
                    label: 'Reply to $name',
                    onTap: onReply,
                    child: SizedBox(height: 44, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(widthFactor: 1, child: Text('Reply', style: ts(12, w: FontWeight.w600, color: c.sub))))),
                  ),
                if (canDelete)
                  Tap(
                    label: 'Delete this reply',
                    onTap: onDelete,
                    child: SizedBox(height: 44, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Center(widthFactor: 1, child: Text('Delete', style: ts(12, w: FontWeight.w600, color: c.sub))))),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
